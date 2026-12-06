ENV['RACK_ENV'] = 'test'

require 'bundler/setup'
require 'dotenv'
require 'uri'
require 'sequel'
require 'securerandom'
require 'bcrypt'
require 'minitest/autorun'
require 'tmpdir'
require 'fileutils'

Dotenv.load(File.expand_path('../.env', __dir__))

def test_database_url
  explicit = ENV['TEST_DATABASE_URL'].to_s
  return explicit unless explicit.empty?

  uri = URI.parse(ENV.fetch('DATABASE_URL'))
  uri.path = '/yaaa_test'
  uri.to_s
end

TEST_DATABASE_URL = test_database_url

def ensure_test_database(url)
  Sequel.connect(url) { |db| db.test_connection }
rescue Sequel::DatabaseConnectionError
  uri = URI.parse(url)
  name = uri.path.delete_prefix('/')
  maintenance = uri.dup
  maintenance.path = '/postgres'

  Sequel.connect(maintenance.to_s) do |db|
    exists = db[:pg_database].where(datname: name).any?
    db.run("CREATE DATABASE #{db.quote_identifier(name)}") unless exists
  end
end

ensure_test_database(TEST_DATABASE_URL)
ENV['DATABASE_URL'] = TEST_DATABASE_URL

require_relative '../config/database'

Sequel.extension :migration
Sequel::Migrator.run(DB, File.expand_path('../db/migrations', __dir__))

require_relative '../app/services/service'
require_relative '../app/services/users/role_assignment'
Dir[File.expand_path('../app/models/*.rb', __dir__)].sort.each { |file| require file }
Dir[File.expand_path('../app/serializers/*.rb', __dir__)].sort.each { |file| require file }
Dir[File.expand_path('../app/services/**/*.rb', __dir__)].sort.each do |file|
  next if file.end_with?('/service.rb', '/role_assignment.rb')

  require file
end
Dir[File.expand_path('../lib/**/*.rb', __dir__)].sort.each { |file| require file }

module TestFixtures
  def point(longitude, latitude)
    Sequel.function(:point, longitude, latitude)
  end

  def create_user(name: 'Test User', email: nil)
    user = User.new(
      name: name,
      email: email || "user-#{SecureRandom.hex(6)}@example.com",
      is_active: true
    )
    user.password = 'password123'
    user.save
    user
  end

  def create_student(user: nil, name: 'Test Student')
    user ||= create_user(name: name)
    Student.create(
      national_student_id: SecureRandom.hex(8),
      local_student_id: SecureRandom.hex(8),
      name: name,
      cohort_year: '2026',
      user_id: user.id
    )
  end

  def create_academic_year(year: '2026/2027')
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

  def create_subject(name: 'Matematika', grade_level: 7)
    Subject.create(name: name, grade_level: grade_level)
  end

  def create_teacher(name: 'Budi Santoso')
    Teacher.create(name: name, employee_number: "T-#{SecureRandom.hex(4)}")
  end

  def create_enrollment(student:, group:, academic_year:, status: 'active')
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
class PostgresTest < Minitest::Test
  include TestFixtures

  def run
    DB.transaction(rollback: :always) { super }
  end
end
