ENV["RACK_ENV"] = "test"

require "bundler/setup"
require "dotenv"
require "uri"
require "sequel"
require "securerandom"
require "bcrypt"
require "base64"
require "ed25519"
require "minitest/autorun"
require "tmpdir"
require "fileutils"

Dotenv.load(File.expand_path("../.env", __dir__))

def test_database_url
  explicit = ENV["TEST_DATABASE_URL"].to_s
  return explicit unless explicit.empty?

  uri = URI.parse(ENV.fetch("DATABASE_URL"))
  uri.path = "/yaaa_test"
  uri.to_s
end

TEST_DATABASE_URL = test_database_url

def ensure_test_database(url)
  Sequel.connect(url) { |db| db.test_connection }
rescue Sequel::DatabaseConnectionError
  uri = URI.parse(url)
  name = uri.path.delete_prefix("/")
  maintenance = uri.dup
  maintenance.path = "/postgres"

  Sequel.connect(maintenance.to_s) do |db|
    exists = db[:pg_database].where(datname: name).any?
    db.run("CREATE DATABASE #{db.quote_identifier(name)}") unless exists
  end
end

ensure_test_database(TEST_DATABASE_URL)
ENV["DATABASE_URL"] = TEST_DATABASE_URL

require_relative "../config/database"

def test_redis_url
  explicit = ENV["TEST_REDIS_URL"].to_s
  return explicit unless explicit.empty?

  uri = URI.parse(ENV.fetch("REDIS_URL"))
  uri.path = "/15"
  uri.to_s
end

ENV["REDIS_URL"] = test_redis_url
require_relative "../config/redis"
REDIS.with { |redis| redis.flushdb }

Sequel.extension :migration
Sequel::Migrator.run(DB, File.expand_path("../db/migrations", __dir__))

require "zeitwerk"

# Mirror config.ru so tests and production resolve constants the same way.
# In particular, modules that are included (Lookup, Validation, Attributes)
# no longer depend on alphabetical require order.
loader = Zeitwerk::Loader.new
%w[app/controllers app/models app/serializers app/services lib routes].each do |dir|
  loader.push_dir(File.expand_path("../#{dir}", __dir__))
end
loader.setup

module TestFixtures
  def point(longitude, latitude)
    Sequel.function(:point, longitude, latitude)
  end

  def create_user(name: "Test User", email: nil)
    user = User.new(
      name: name,
      email: email || "user-#{SecureRandom.hex(6)}@example.com",
      is_active: true
    )
    user.password = "password123"
    user.save
    user
  end

  def create_role(name)
    Role.find_or_create(name: name)
  end

  def assign_role(user, name)
    role = create_role(name)
    UserRole.find_or_create(user_id: user.id, role_id: role.id)
    user
  end

  DeviceKeys = Struct.new(:device, :signing_key, keyword_init: true)

  def create_device(user:, uid: nil, device_name: "Test Device")
    signing_key = Ed25519::SigningKey.generate
    device = Device.create(
      user_id: user.id,
      uid: uid || SecureRandom.uuid,
      device_name: device_name,
      public_key: Base64.strict_encode64(signing_key.verify_key.to_bytes),
      last_used_at: Time.now.utc
    )
    DeviceKeys.new(device: device, signing_key: signing_key)
  end

  def sign_request(keys, action:, content_digest:, timestamp: Time.now.to_i,
                   nonce: SecureRandom.urlsafe_base64(24))
    payload = Helpers::RequestSignature.payload(
      device_uid: keys.device.uid,
      action: action,
      timestamp: timestamp,
      nonce: nonce,
      content_digest: content_digest
    )

    {
      timestamp: timestamp,
      nonce: nonce,
      signature: Base64.strict_encode64(keys.signing_key.sign(payload))
    }
  end

  def create_student(user: nil, name: "Test Student")
    user ||= create_user(name: name)
    Student.create(
      national_student_id: SecureRandom.hex(8),
      local_student_id: SecureRandom.hex(8),
      name: name,
      cohort_year: "2026",
      user_id: user.id
    )
  end

  def create_academic_year(year: "2026/2027")
    AcademicYear.create(year: year, is_active: true)
  end

  def create_group(academic_year:, name: nil, grade_level: 7)
    StudyGroup.create(
      name: name || "Group #{SecureRandom.hex(2)}",
      grade_level: grade_level,
      academic_year_id: academic_year.id
    )
  end

  def create_venue
    Venue.create(
      name: "Venue #{SecureRandom.hex(2)}",
      location: point(106.8272, -6.1754),
      radius: 100
    )
  end

  def create_room(location: false, radius: 50)
    attributes = {
      name: "Room #{SecureRandom.hex(2)}",
      venue_id: create_venue.id,
      radius: radius
    }
    attributes[:location] = point(106.8272, -6.1754) if location
    Room.create(attributes)
  end

  def create_subject(name: "Matematika", grade_level: 7)
    Subject.create(name: name, grade_level: grade_level)
  end

  def create_teacher(name: "Budi Santoso")
    Teacher.create(name: name, employee_number: "T-#{SecureRandom.hex(4)}")
  end

  def create_enrollment(student:, group:, academic_year:, status: "active")
    StudentEnrollment.create(
      student_id: student.id,
      study_group_id: group.id,
      academic_year_id: academic_year.id,
      status: status
    )
  end

  def create_schedule(group:, room:, subject:, teacher:, day_of_week:, start_time:, end_time:)
    Schedule.create(
      study_group_id: group.id,
      room_id: room.id,
      subject_id: subject.id,
      teacher_id: teacher.id,
      day_of_week: day_of_week,
      start_time: start_time,
      end_time: end_time
    )
  end

  def create_teacher_user(name: "Budi Santoso")
    user = create_user(name: name)
    assign_role(user, "teacher")
    teacher = create_teacher(name: name)
    teacher.update(user_id: user.id)
    [user, teacher]
  end

  def create_request(student:, kind: "excused", start_date: Date.today, end_date: nil,
                     reason: "Demam", request_status: "on_review", file_url: nil,
                     closed_by: nil, closed_at: nil)
    RequestAttendance.create(
      student_id: student.id,
      start_date: start_date,
      end_date: end_date,
      status: kind,
      request_status: request_status,
      request_reason: reason,
      file_url: file_url,
      closed_by: closed_by&.id,
      closed_at: closed_at
    )
  end

  # Redis is external to Postgres, so tests that need a specific geo result
  # replace the cache lookup for the duration of the block.
  def with_room_geo(state)
    singleton = Helpers::RoomGeoCache.singleton_class
    original = Helpers::RoomGeoCache.method(:inside?)

    singleton.send(:remove_method, :inside?)
    singleton.define_method(:inside?) { |**_| state }
    yield
  ensure
    singleton.send(:remove_method, :inside?)
    singleton.define_method(:inside?, original)
  end
end

# Every DB-backed test runs inside a transaction that is always rolled back.
# auto_savepoint lets a service's own DB.transaction roll back to a savepoint
# instead of leaking Sequel::Rollback into Minitest.
class PostgresTest < Minitest::Test
  include TestFixtures

  def run
    DB.transaction(rollback: :always, auto_savepoint: true) { super }
  end
end
