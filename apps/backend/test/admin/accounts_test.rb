require 'minitest/autorun'
require 'sequel'
require 'time'

require_relative '../../lib/modules/authenticable'
require_relative '../../app/controllers/controller'
require_relative '../../app/controllers/admin/searchable'
require_relative '../../app/controllers/admin/accounts_controller'
require_relative '../../app/services/service'
require_relative '../../app/serializers/admin/account_serializer'
require_relative '../../app/services/admin/create_account_service'
require_relative '../../app/services/admin/reset_account_password_service'
require_relative '../../app/services/admin/set_account_active_service'

class AccountsTest < Minitest::Test
  FakeRole = Struct.new(:id, :name, keyword_init: true)
  FakeUserRole = Struct.new(:id, :user_id, :role_id, keyword_init: true)
  FakeStudent = Struct.new(:id, :user_id, :name, :local_student_id, :national_student_id, :cohort_year, keyword_init: true)
  FakeTeacher = Struct.new(:id, :user_id, :name, :employee_number, :work_email, keyword_init: true)
  FakeStaff = Struct.new(:id, :user_id, :name, :employee_number, keyword_init: true)
  FakeStudyGroup = Struct.new(:id, :academic_year_id, :deleted_at, keyword_init: true)

  class FakeUserRecord
    attr_accessor :id, :name, :email, :password, :is_active, :deleted_at, :last_login_at, :roles

    def initialize(
      id:, name:, email:, password: nil, is_active: true,
      deleted_at: nil, last_login_at: nil, roles: []
    )
      @id = id
      @name = name
      @email = email
      @password = password
      @is_active = is_active
      @deleted_at = deleted_at
      @last_login_at = last_login_at
      @roles = roles
    end

    def has_role?(*names)
      target = names.flatten.map { |n| n.to_s.downcase.strip }
      roles.any? { |role| target.include?(role.name.to_s.downcase) }
    end

    def update(attrs)
      attrs.each { |key, value| public_send("#{key}=", value) }
      self
    end
  end

  class FakeDeviceRecord
    attr_accessor :id, :user_id, :deleted_at, :revoked

    def initialize(id:, user_id:, deleted_at: nil)
      @id = id
      @user_id = user_id
      @deleted_at = deleted_at
      @revoked = false
    end

    def revoke!
      @revoked = true
      @user_id = nil
      @deleted_at = Time.now.utc
    end
  end

  class FakeEnrollmentRecord
    attr_accessor :id, :student_id, :study_group_id, :academic_year_id, :status, :deleted_at

    def initialize(id:, student_id:, study_group_id:, academic_year_id:, status: 'active', deleted_at: nil)
      @id = id
      @student_id = student_id
      @study_group_id = study_group_id
      @academic_year_id = academic_year_id
      @status = status
      @deleted_at = deleted_at
    end

    def update(attrs)
      attrs.each { |key, value| public_send("#{key}=", value) }
      self
    end
  end

  class FakeDataset
    def initialize(records)
      @records = records
    end

    def where(conditions)
      matched = @records.select do |record|
        conditions.all? do |key, value|
          actual = record.public_send(key)
          value.is_a?(Array) ? value.include?(actual) : actual == value
        end
      end
      FakeDataset.new(matched)
    end

    def exclude(conditions)
      matched = @records.reject do |record|
        conditions.all? do |key, value|
          actual = record.public_send(key)
          value.nil? ? actual.nil? : actual == value
        end
      end
      FakeDataset.new(matched)
    end

    def eager(*_associations)
      self
    end

    def select(column)
      @records.map { |record| record.public_send(column) }
    end

    def any?
      @records.any?
    end

    def count
      @records.size
    end

    def first
      @records.first
    end

    def all
      @records
    end
  end

  class FakeModel
    attr_reader :records

    def initialize(records = [], &creator)
      @records = records
      @creator = creator
      @next_id = (records.map(&:id).max || 0) + 1
    end

    def active
      if @records.first.respond_to?(:is_active)
        where(is_active: true, deleted_at: nil)
      elsif @records.first.is_a?(FakeDeviceRecord)
        FakeDataset.new(@records).where(deleted_at: nil).exclude(user_id: nil)
      else
        where(deleted_at: nil)
      end
    end

    def where(conditions)
      FakeDataset.new(@records).where(conditions)
    end

    def eager(*_associations)
      FakeDataset.new(@records)
    end

    def create(attrs)
      record = @creator.call(@next_id, attrs)
      @next_id += 1
      @records << record
      record
    end

    def snapshot
      @records.dup
    end

    def restore!(snap)
      @records.replace(snap)
    end
  end

  class FakeDB
    attr_reader :transactions

    def initialize(models = [])
      @models = models
      @transactions = 0
    end

    def transaction
      @transactions += 1
      snapshots = @models.map { |m| [m, m.snapshot] }
      yield
    rescue StandardError
      snapshots.each { |m, snap| m.restore!(snap) }
      raise
    end
  end

  class SearchHarness
    include Admin::Searchable

    attr_reader :params, :request

    def initialize(params = {}, request_params = {})
      @params = params
      @request = Struct.new(:params).new(request_params)
    end

    def filter(dataset, columns)
      apply_search(dataset, search_query, columns)
    end
  end

  def build_user_model(records = [])
    FakeModel.new(records) do |id, attrs|
      FakeUserRecord.new(
        id: id,
        name: attrs.fetch(:name),
        email: attrs.fetch(:email),
        password: attrs[:password],
        is_active: true
      )
    end
  end

  def build_role_model(records = nil)
    records ||= [
      FakeRole.new(id: 1, name: 'admin'),
      FakeRole.new(id: 2, name: 'teacher'),
      FakeRole.new(id: 3, name: 'student')
    ]
    FakeModel.new(records) { |id, attrs| FakeRole.new(id: id, name: attrs.fetch(:name)) }
  end

  def build_user_role_model(user_model, role_model, records = [])
    FakeModel.new(records) do |id, attrs|
      ur = FakeUserRole.new(id: id, user_id: attrs.fetch(:user_id), role_id: attrs.fetch(:role_id))
      user = user_model.where(id: ur.user_id).first
      role = role_model.where(id: ur.role_id).first
      user.roles << role if user && role
      ur
    end
  end

  def test_account_serializer_shape_and_inactive_users
    login_time = Time.utc(2026, 12, 1, 8, 30, 0)
    active_user = FakeUserRecord.new(
      id: 1,
      name: 'Admin User',
      email: 'admin@example.com',
      is_active: true,
      roles: [FakeRole.new(id: 1, name: 'admin')],
      last_login_at: login_time
    )
    inactive_user = FakeUserRecord.new(
      id: 2,
      name: 'Former User',
      email: 'former@example.com',
      is_active: false,
      roles: [],
      last_login_at: nil
    )

    payload = Admin::AccountSerializer.render_as_hash([active_user, inactive_user])
    assert_equal(
      [
        {
          id: 1,
          name: 'Admin User',
          email: 'admin@example.com',
          is_active: true,
          roles: ['admin'],
          last_login_at: '2026-12-01T08:30:00Z'
        },
        {
          id: 2,
          name: 'Former User',
          email: 'former@example.com',
          is_active: false,
          roles: [],
          last_login_at: nil
        }
      ],
      payload
    )
  end

  def test_search_builds_case_insensitive_filter_across_account_columns
    db = Sequel.mock(host: :postgres)
    base = db[:users]
    sql = SearchHarness.new({ 'q' => 'Admin' }).filter(base, Admin::AccountsController::SEARCH_COLUMNS).sql

    assert_includes sql, '"name" ILIKE \'%Admin%\''
    assert_includes sql, '"email" ILIKE \'%Admin%\''
  end

  def test_create_account_validations
    user_model = build_user_model([FakeUserRecord.new(id: 1, name: 'Existing', email: 'taken@example.com')])
    role_model = build_role_model
    user_role_model = build_user_role_model(user_model, role_model)
    student_model = FakeModel.new([
      FakeStudent.new(id: 1, user_id: 99, name: 'S', local_student_id: 'NIS1', national_student_id: 'NISN1', cohort_year: '2026')
    ]) { |id, a| FakeStudent.new(id: id, **a) }
    teacher_model = FakeModel.new([
      FakeTeacher.new(id: 1, user_id: 98, name: 'T', employee_number: 'NIP1', work_email: 't@example.com')
    ]) { |id, a| FakeTeacher.new(id: id, **a) }
    staff_model = FakeModel.new([
      FakeStaff.new(id: 1, user_id: 1, name: 'A', employee_number: 'ADM1')
    ]) { |id, a| FakeStaff.new(id: id, **a) }
    study_group_model = FakeModel.new([
      FakeStudyGroup.new(id: 10, academic_year_id: 1, deleted_at: nil),
      FakeStudyGroup.new(id: 11, academic_year_id: 1, deleted_at: Time.now.utc)
    ]) { |id, a| FakeStudyGroup.new(id: id, **a) }
    enrollment_model = FakeModel.new { |id, a| FakeEnrollmentRecord.new(id: id, **a) }
    db = FakeDB.new([user_model, user_role_model, student_model, teacher_model, staff_model, enrollment_model])

    call_create = lambda do |attrs|
      Admin::CreateAccountService.call(
        attributes: attrs,
        user_model: user_model, role_model: role_model, user_role_model: user_role_model,
        student_model: student_model, teacher_model: teacher_model, staff_model: staff_model,
        study_group_model: study_group_model, enrollment_model: enrollment_model, db: db
      )
    end

    assert_equal ['invalid_kind'], call_create.call('kind' => 'parent').errors
    assert_equal ['name_required'], call_create.call('kind' => 'student', 'name' => ' ').errors
    assert_equal ['email_required'], call_create.call('kind' => 'student', 'name' => 'A', 'email' => '').errors
    assert_equal ['invalid_email'], call_create.call('kind' => 'student', 'name' => 'A', 'email' => 'bad').errors

    dup_email = call_create.call('kind' => 'student', 'name' => 'A', 'email' => 'TAKEN@example.com', 'password' => 'password123')
    assert_equal [409, ['email_already_exists']], [dup_email.status, dup_email.errors]

    short_pw = call_create.call('kind' => 'student', 'name' => 'A', 'email' => 'new@example.com', 'password' => 'short')
    assert_equal [422, ['password_too_short']], [short_pw.status, short_pw.errors]

    bad_group = call_create.call(
      'kind' => 'student', 'name' => 'A', 'email' => 'new@example.com', 'password' => 'password123',
      'local_student_id' => 'NIS2', 'national_student_id' => 'NISN2', 'cohort_year' => '2026',
      'study_group_id' => 11
    )
    assert_equal [422, ['study_group_not_found']], [bad_group.status, bad_group.errors]

    dup_nis = call_create.call(
      'kind' => 'student', 'name' => 'A', 'email' => 'new@example.com', 'password' => 'password123',
      'local_student_id' => 'NIS1', 'national_student_id' => 'NISN2', 'cohort_year' => '2026'
    )
    assert_equal [409, ['student_number_taken']], [dup_nis.status, dup_nis.errors]

    missing_emp = call_create.call(
      'kind' => 'teacher', 'name' => 'B', 'email' => 'newt@example.com', 'password' => 'password123'
    )
    assert_equal [422, ['employee_number_required']], [missing_emp.status, missing_emp.errors]

    dup_emp = call_create.call(
      'kind' => 'admin', 'name' => 'C', 'email' => 'newa@example.com', 'password' => 'password123',
      'employee_number' => 'ADM1'
    )
    assert_equal [409, ['employee_number_taken']], [dup_emp.status, dup_emp.errors]
    assert_equal 0, db.transactions
  end

  def test_create_account_creates_user_role_profile_and_optional_enrollment_in_transaction
    user_model = build_user_model
    role_model = build_role_model
    user_role_model = build_user_role_model(user_model, role_model)
    student_model = FakeModel.new { |id, a| FakeStudent.new(id: id, **a) }
    teacher_model = FakeModel.new { |id, a| FakeTeacher.new(id: id, **a) }
    staff_model = FakeModel.new { |id, a| FakeStaff.new(id: id, **a) }
    study_group_model = FakeModel.new([FakeStudyGroup.new(id: 10, academic_year_id: 5, deleted_at: nil)])
    enrollment_model = FakeModel.new { |id, a| FakeEnrollmentRecord.new(id: id, **a) }
    db = FakeDB.new([user_model, user_role_model, student_model, teacher_model, staff_model, enrollment_model])

    student_res = Admin::CreateAccountService.call(
      attributes: {
        'kind' => 'student',
        'name' => 'Dewi',
        'email' => 'Dewi@Example.com',
        'password' => 'password123',
        'local_student_id' => '26010',
        'national_student_id' => '0071234599',
        'cohort_year' => '2026',
        'study_group_id' => 10
      },
      user_model: user_model, role_model: role_model, user_role_model: user_role_model,
      student_model: student_model, teacher_model: teacher_model, staff_model: staff_model,
      study_group_model: study_group_model, enrollment_model: enrollment_model, db: db
    )
    assert student_res.success?
    assert_equal 201, student_res.status
    assert_equal ['student'], student_res.data[:roles]
    assert_equal 'dewi@example.com', student_res.data[:email]
    assert_equal 1, student_model.records.size
    assert_equal 1, enrollment_model.records.size
    assert_equal 5, enrollment_model.records.first.academic_year_id

    teacher_res = Admin::CreateAccountService.call(
      attributes: {
        'kind' => 'teacher',
        'name' => 'Pak Anton',
        'email' => 'anton@example.com',
        'password' => 'password123',
        'employee_number' => 'T010'
      },
      user_model: user_model, role_model: role_model, user_role_model: user_role_model,
      student_model: student_model, teacher_model: teacher_model, staff_model: staff_model,
      study_group_model: study_group_model, enrollment_model: enrollment_model, db: db
    )
    assert teacher_res.success?
    assert_equal ['teacher'], teacher_res.data[:roles]
    assert_equal 'anton@example.com', teacher_model.records.first.work_email

    admin_res = Admin::CreateAccountService.call(
      attributes: {
        'kind' => 'admin',
        'name' => 'Staff TU',
        'email' => 'tu@example.com',
        'password' => 'password123',
        'employee_number' => 'ADM10'
      },
      user_model: user_model, role_model: role_model, user_role_model: user_role_model,
      student_model: student_model, teacher_model: teacher_model, staff_model: staff_model,
      study_group_model: study_group_model, enrollment_model: enrollment_model, db: db
    )
    assert admin_res.success?
    assert_equal ['admin'], admin_res.data[:roles]
    assert_equal 'ADM10', staff_model.records.first.employee_number
    assert_equal 3, db.transactions
  end

  def test_create_account_rolls_back_all_writes_on_unique_constraint_race
    user_model = build_user_model
    role_model = build_role_model
    user_role_model = build_user_role_model(user_model, role_model)
    failing_staff_model = FakeModel.new { |_id, _a| raise Sequel::UniqueConstraintViolation, 'employee_number unique' }
    student_model = FakeModel.new
    teacher_model = FakeModel.new
    study_group_model = FakeModel.new
    enrollment_model = FakeModel.new
    db = FakeDB.new([user_model, user_role_model, failing_staff_model])

    result = Admin::CreateAccountService.call(
      attributes: {
        'kind' => 'admin',
        'name' => 'Staff TU',
        'email' => 'tu@example.com',
        'password' => 'password123',
        'employee_number' => 'ADM10'
      },
      user_model: user_model, role_model: role_model, user_role_model: user_role_model,
      student_model: student_model, teacher_model: teacher_model, staff_model: failing_staff_model,
      study_group_model: study_group_model, enrollment_model: enrollment_model, db: db
    )

    assert result.failure?
    assert_equal 409, result.status
    assert_equal ['employee_number_taken'], result.errors
    assert_empty user_model.records
    assert_empty user_role_model.records
  end

  def test_reset_password_updates_password_and_revokes_active_devices
    user = FakeUserRecord.new(id: 5, name: 'Guru', email: 'guru@example.com', password: 'oldpassword')
    user_model = build_user_model([user])
    active_device = FakeDeviceRecord.new(id: 1, user_id: 5, deleted_at: nil)
    other_device = FakeDeviceRecord.new(id: 2, user_id: 6, deleted_at: nil)
    device_model = FakeModel.new([active_device, other_device])
    db = FakeDB.new

    missing = Admin::ResetAccountPasswordService.call(
      id: 99, password: 'newpassword1', user_model: user_model, device_model: device_model, db: db
    )
    assert_equal [true, 404, ['account_not_found']], [missing.failure?, missing.status, missing.errors]

    short = Admin::ResetAccountPasswordService.call(
      id: 5, password: 'short', user_model: user_model, device_model: device_model, db: db
    )
    assert_equal [true, 422, ['password_too_short']], [short.failure?, short.status, short.errors]

    ok = Admin::ResetAccountPasswordService.call(
      id: 5, password: 'newpassword1', user_model: user_model, device_model: device_model, db: db
    )
    assert ok.success?
    assert_equal 200, ok.status
    assert_equal 'newpassword1', user.password
    assert active_device.revoked
    refute other_device.revoked
  end

  def test_set_account_active_guards_self_and_last_admin_and_toggles_state
    admin_role = FakeRole.new(id: 1, name: 'admin')
    student_role = FakeRole.new(id: 3, name: 'student')

    actor_admin = FakeUserRecord.new(id: 1, name: 'Admin 1', email: 'a1@example.com', is_active: true, roles: [admin_role])
    student_user = FakeUserRecord.new(id: 2, name: 'Student 1', email: 's1@example.com', is_active: true, roles: [student_role])
    second_admin = FakeUserRecord.new(id: 3, name: 'Admin 2', email: 'a2@example.com', is_active: false, deleted_at: Time.now.utc, roles: [admin_role])

    user_model = build_user_model([actor_admin, student_user, second_admin])
    role_model = build_role_model([admin_role, student_role])
    user_role_model = FakeModel.new([
      FakeUserRole.new(id: 1, user_id: 1, role_id: 1),
      FakeUserRole.new(id: 2, user_id: 2, role_id: 3),
      FakeUserRole.new(id: 3, user_id: 3, role_id: 1)
    ])
    student_device = FakeDeviceRecord.new(id: 10, user_id: 2, deleted_at: nil)
    device_model = FakeModel.new([student_device])
    db = FakeDB.new

    call_active = lambda do |id:, actor:, is_active:|
      Admin::SetAccountActiveService.call(
        id: id, actor: actor, is_active: is_active,
        user_model: user_model, role_model: role_model,
        user_role_model: user_role_model, device_model: device_model, db: db
      )
    end

    # Cannot deactivate self
    self_res = call_active.call(id: 1, actor: actor_admin, is_active: false)
    assert_equal [true, 422, ['cannot_deactivate_self']], [self_res.failure?, self_res.status, self_res.errors]

    # Cannot deactivate last active admin (actor != target case)
    last_admin_res = call_active.call(id: 1, actor: second_admin, is_active: false)
    assert_equal [true, 422, ['last_admin_required']],
                 [last_admin_res.failure?, last_admin_res.status, last_admin_res.errors]

    # Deactivate student: sets is_active=false, deleted_at, revokes active devices
    deact_res = call_active.call(id: 2, actor: actor_admin, is_active: false)
    assert deact_res.success?
    assert_equal 200, deact_res.status
    refute student_user.is_active
    refute_nil student_user.deleted_at
    assert student_device.revoked
    assert_equal false, deact_res.data[:is_active]

    # Reactivate inactive admin: sets is_active=true, clears deleted_at
    react_res = call_active.call(id: 3, actor: actor_admin, is_active: true)
    assert react_res.success?
    assert_equal 200, react_res.status
    assert second_admin.is_active
    assert_nil second_admin.deleted_at
    assert_equal true, react_res.data[:is_active]

    # Now there are 2 active admins, so deactivating admin 3 is allowed
    deact_admin2 = call_active.call(id: 3, actor: actor_admin, is_active: false)
    assert deact_admin2.success?
    refute second_admin.is_active
  end
end
