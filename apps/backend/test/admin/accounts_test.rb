require_relative '../test_helper'

class AccountsTest < PostgresTest
  def test_account_serializer_shape_and_inactive_users
    login_time = Time.utc(2026, 12, 1, 8, 30, 0)
    active_user = create_user(name: 'Admin User', email: 'admin@example.com')
    active_user.update(last_login_at: login_time)
    assign_role(active_user, 'admin')

    inactive_user = create_user(name: 'Former User', email: 'former@example.com')
    inactive_user.update(is_active: false, deleted_at: Time.now.utc)

    payload = AccountSerializer.render_as_hash([active_user, inactive_user])
    assert_equal(
      [
        {
          id: active_user.id,
          name: 'Admin User',
          email: 'admin@example.com',
          is_active: true,
          roles: ['admin'],
          last_login_at: '2026-12-01T08:30:00Z'
        },
        {
          id: inactive_user.id,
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
    sql = Helpers::Searchable.apply(base, 'Admin', User::SEARCH_COLUMNS).sql

    assert_includes sql, '"name" ILIKE \'%Admin%\''
    assert_includes sql, '"email" ILIKE \'%Admin%\''
    assert_includes sql, 'LIMIT 200'
  end

  def test_roles_ensure_assigned_service_assigns_role_idempotently
    user = create_user(name: 'A')

    missing_name = Roles::EnsureAssignedService.call(user_id: user.id, role_name: ' ')
    assert_equal [422, ['role_name_required']], [missing_name.status, missing_name.errors]

    res1 = Roles::EnsureAssignedService.call(user_id: user.id, role_name: 'student')
    res2 = Roles::EnsureAssignedService.call(user_id: user.id, role_name: 'student')
    assert res1.success?
    assert res2.success?
    assert_equal 1, UserRole.where(user_id: user.id).count
    assert_equal ['student'], user.reload.role_names
  end

  def test_accounts_create_profile_service_validates_and_creates_profiles
    user = create_user(name: 'Dewi', email: 'dewi@example.com')
    Student.create(
      user_id: create_user(name: 'Existing Student').id,
      name: 'S', local_student_id: 'NIS1', national_student_id: 'NISN1', cohort_year: '2026'
    )
    Teacher.create(
      user_id: create_user(name: 'Existing Teacher').id,
      name: 'T', employee_number: 'NIP1', work_email: 't@example.com'
    )
    Staff.create(
      user_id: create_user(name: 'Existing Staff').id,
      name: 'A', employee_number: 'ADM1'
    )

    dup_nis = Accounts::CreateProfileService.call(
      kind: 'student',
      user: user,
      attributes: { 'local_student_id' => 'NIS1', 'national_student_id' => 'NISN2', 'cohort_year' => '2026' }
    )
    assert_equal [409, ['student_number_taken']], [dup_nis.status, dup_nis.errors]

    missing_emp = Accounts::CreateProfileService.call(
      kind: 'teacher', user: user, attributes: {}
    )
    assert_equal [422, ['employee_number_required']], [missing_emp.status, missing_emp.errors]

    dup_emp = Accounts::CreateProfileService.call(
      kind: 'admin', user: user, attributes: { 'employee_number' => 'ADM1' }
    )
    assert_equal [409, ['employee_number_taken']], [dup_emp.status, dup_emp.errors]

    teacher_ok = Accounts::CreateProfileService.call(
      kind: 'teacher', user: user, attributes: { 'employee_number' => 'NIP2' }
    )
    assert teacher_ok.success?
    assert_equal 'dewi@example.com', teacher_ok.data.work_email
  end

  def test_create_account_creates_user_role_profile_and_optional_enrollment_in_transaction
    year = create_academic_year
    group = create_group(academic_year: year)

    bad_kind = Accounts::CreateService.call(attributes: { 'kind' => 'parent' })
    assert_equal [422, ['invalid_kind']], [bad_kind.status, bad_kind.errors]

    bad_group = Accounts::CreateService.call(
      attributes: {
        'kind' => 'student', 'name' => 'A', 'email' => 'a@example.com', 'password' => 'password123',
        'local_student_id' => '26010', 'national_student_id' => '0071234599', 'cohort_year' => '2026',
        'study_group_id' => 999_999
      }
    )
    assert_equal [422, ['study_group_not_found']], [bad_group.status, bad_group.errors]
    refute User.where(email: 'a@example.com').any?

    student_res = Accounts::CreateService.call(
      attributes: {
        'kind' => 'student',
        'name' => 'Dewi',
        'email' => 'Dewi@Example.com',
        'password' => 'password123',
        'local_student_id' => '26010',
        'national_student_id' => '0071234599',
        'cohort_year' => '2026',
        'study_group_id' => group.id
      }
    )
    assert student_res.success?
    assert_equal 201, student_res.status
    assert_equal ['student'], student_res.data[:roles]
    assert_equal 'dewi@example.com', student_res.data[:email]

    student = Student.where(national_student_id: '0071234599').first
    refute_nil student
    enrollment = StudentEnrollment.where(student_id: student.id).first
    refute_nil enrollment
    assert_equal group.academic_year_id, enrollment.academic_year_id

    teacher_res = Accounts::CreateService.call(
      attributes: {
        'kind' => 'teacher',
        'name' => 'Pak Anton',
        'email' => 'anton@example.com',
        'password' => 'password123',
        'employee_number' => 'T010'
      }
    )
    assert teacher_res.success?
    assert_equal ['teacher'], teacher_res.data[:roles]
    assert_equal 'anton@example.com', Teacher.where(employee_number: 'T010').first.work_email

    admin_res = Accounts::CreateService.call(
      attributes: {
        'kind' => 'admin',
        'name' => 'Staff TU',
        'email' => 'tu@example.com',
        'password' => 'password123',
        'employee_number' => 'ADM10'
      }
    )
    assert admin_res.success?
    assert_equal ['admin'], admin_res.data[:roles]
    assert_equal 'ADM10', Staff.where(employee_number: 'ADM10').first.employee_number
  end

  def test_create_account_rolls_back_all_writes_when_profile_step_fails
    # The pre-check only looks at employee_number, so a duplicate work_email is
    # caught by the database unique constraint after the user and role writes.
    Teacher.create(
      user_id: create_user(name: 'Existing Teacher').id,
      name: 'Existing', employee_number: 'T999', work_email: 'dewi@example.com'
    )

    result = Accounts::CreateService.call(
      attributes: {
        'kind' => 'teacher',
        'name' => 'Dewi',
        'email' => 'dewi@example.com',
        'password' => 'password123',
        'employee_number' => 'T010'
      }
    )

    assert result.failure?
    assert_equal 409, result.status
    assert_equal ['employee_number_taken'], result.errors
    refute User.where(email: 'dewi@example.com').any?
    refute Teacher.where(employee_number: 'T010').any?
  end

  def test_reset_password_updates_password_and_revokes_active_devices
    user = create_user(name: 'Guru', email: 'guru@example.com')
    other = create_user(name: 'Other', email: 'other@example.com')
    active_device = Device.create(
      user_id: user.id, uid: SecureRandom.uuid,
      device_name: 'Phone', public_key: SecureRandom.hex(16)
    )
    other_device = Device.create(
      user_id: other.id, uid: SecureRandom.uuid,
      device_name: 'Tablet', public_key: SecureRandom.hex(16)
    )

    missing = Accounts::ResetPasswordService.call(id: 999_999, password: 'newpassword1')
    assert_equal [true, 404, ['account_not_found']], [missing.failure?, missing.status, missing.errors]

    short = Accounts::ResetPasswordService.call(id: user.id, password: 'short')
    assert_equal [true, 422, ['password_too_short']], [short.failure?, short.status, short.errors]

    ok = Accounts::ResetPasswordService.call(id: user.id, password: 'newpassword1')
    assert ok.success?
    assert_equal 200, ok.status
    assert User.where(id: user.id).first.check_password('newpassword1')

    active_device.reload
    assert_nil active_device.user_id
    refute_nil active_device.deleted_at

    other_device.reload
    assert_equal other.id, other_device.user_id
    assert_nil other_device.deleted_at
  end

  def test_set_account_active_guards_self_and_last_admin_and_toggles_state
    actor_admin = create_user(name: 'Admin 1', email: 'a1@example.com')
    assign_role(actor_admin, 'admin')
    student_user = create_user(name: 'Student 1', email: 's1@example.com')
    assign_role(student_user, 'student')
    second_admin = create_user(name: 'Admin 2', email: 'a2@example.com')
    assign_role(second_admin, 'admin')
    second_admin.update(is_active: false, deleted_at: Time.now.utc)

    student_device = Device.create(
      user_id: student_user.id, uid: SecureRandom.uuid,
      device_name: 'Phone', public_key: SecureRandom.hex(16)
    )

    self_res = Accounts::SetActiveService.call(id: actor_admin.id, actor: actor_admin, is_active: false)
    assert_equal [true, 422, ['cannot_deactivate_self']],
                 [self_res.failure?, self_res.status, self_res.errors]

    last_admin_res = Accounts::SetActiveService.call(id: actor_admin.id, actor: second_admin, is_active: false)
    assert_equal [true, 422, ['last_admin_required']],
                 [last_admin_res.failure?, last_admin_res.status, last_admin_res.errors]

    deact_res = Accounts::SetActiveService.call(id: student_user.id, actor: actor_admin, is_active: false)
    assert deact_res.success?
    assert_equal 200, deact_res.status
    student_user.reload
    refute student_user.is_active
    refute_nil student_user.deleted_at
    student_device.reload
    assert_nil student_device.user_id
    refute_nil student_device.deleted_at
    assert_equal false, deact_res.data[:is_active]

    react_res = Accounts::SetActiveService.call(id: second_admin.id, actor: actor_admin, is_active: true)
    assert react_res.success?
    assert_equal 200, react_res.status
    second_admin.reload
    assert second_admin.is_active
    assert_nil second_admin.deleted_at
    assert_equal true, react_res.data[:is_active]

    deact_admin2 = Accounts::SetActiveService.call(id: second_admin.id, actor: actor_admin, is_active: false)
    assert deact_admin2.success?
    refute second_admin.reload.is_active
  end
end
