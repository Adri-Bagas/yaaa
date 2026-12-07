require_relative '../test_helper'

class EnrollmentsTest < PostgresTest
  def test_create_service_validates_active_student_and_study_group
    year = create_academic_year
    group = create_group(academic_year: year)

    deleted_student = create_student
    deleted_student.update(deleted_at: Time.now.utc)

    missing_student = Enrollments::CreateService.call(
      attributes: { 'student_id' => deleted_student.id, 'study_group_id' => group.id }
    )
    assert_equal [true, 404, ['student_not_found']],
                 [missing_student.failure?, missing_student.status, missing_student.errors]

    active_student = create_student
    missing_group = Enrollments::CreateService.call(
      attributes: { 'student_id' => active_student.id, 'study_group_id' => 99_999 }
    )
    assert_equal [true, 404, ['study_group_not_found']],
                 [missing_group.failure?, missing_group.status, missing_group.errors]
  end

  def test_create_service_inserts_enrollment_and_rejects_duplicate_in_same_year
    first_year = create_academic_year(year: '2026/2027')
    next_year = create_academic_year(year: '2027/2028')
    group_7a = create_group(academic_year: first_year, name: '7A')
    group_7b = create_group(academic_year: first_year, name: '7B')
    group_8a = create_group(academic_year: next_year, name: '8A')
    student = create_student

    created = Enrollments::CreateService.call(
      attributes: { 'student_id' => student.id, 'study_group_id' => group_7a.id }
    )
    assert created.success?
    assert_equal 201, created.status
    assert_equal(
      { enrollment_id: StudentEnrollment.where(student_id: student.id).first.id,
        student_id: student.id, study_group_id: group_7a.id },
      created.data
    )

    duplicate = Enrollments::CreateService.call(
      attributes: { 'student_id' => student.id, 'study_group_id' => group_7b.id }
    )
    assert_equal [true, 409, ['enrollment_already_exists']],
                 [duplicate.failure?, duplicate.status, duplicate.errors]

    next_year_res = Enrollments::CreateService.call(
      attributes: { 'student_id' => student.id, 'study_group_id' => group_8a.id }
    )
    assert next_year_res.success?
    assert_equal 201, next_year_res.status
    assert_equal 2, StudentEnrollment.where(student_id: student.id).count
  end

  def test_update_service_moves_or_reactivates_existing_enrollment
    year = create_academic_year
    group_7a = create_group(academic_year: year, name: '7A')
    group_7b = create_group(academic_year: year, name: '7B')
    student = create_student

    missing = Enrollments::UpdateService.call(
      attributes: { 'student_id' => student.id, 'study_group_id' => group_7b.id }
    )
    assert_equal [true, 404, ['enrollment_not_found']],
                 [missing.failure?, missing.status, missing.errors]

    existing = create_enrollment(student: student, group: group_7a, academic_year: year)
    existing.update(deleted_at: Time.now.utc, status: 'promoted')

    moved = Enrollments::UpdateService.call(
      attributes: { 'student_id' => student.id, 'study_group_id' => group_7b.id }
    )
    assert moved.success?
    assert_equal 200, moved.status
    assert_equal(
      { enrollment_id: existing.id, student_id: student.id, study_group_id: group_7b.id },
      moved.data
    )
    assert_equal 1, StudentEnrollment.where(student_id: student.id).count
    existing.reload
    assert_equal 'active', existing.status
    assert_nil existing.deleted_at
  end

  def test_update_service_reactivates_by_enrollment_id
    year = create_academic_year
    group = create_group(academic_year: year)
    student = create_student
    existing = create_enrollment(student: student, group: group, academic_year: year, status: 'promoted')
    existing.update(deleted_at: Time.now.utc)

    moved = Enrollments::UpdateService.call(
      id: existing.id,
      attributes: { 'student_id' => student.id, 'study_group_id' => group.id }
    )
    assert moved.success?
    assert_equal 200, moved.status
    existing.reload
    assert_equal 'active', existing.status
    assert_nil existing.deleted_at
  end

  def test_remove_enrollment_soft_deletes_and_returns_204
    year = create_academic_year
    group = create_group(academic_year: year)
    student = create_student
    enrollment = create_enrollment(student: student, group: group, academic_year: year)

    removed = Enrollments::RemoveService.call(id: enrollment.id)
    assert removed.success?
    assert_equal 204, removed.status
    refute_nil enrollment.reload.deleted_at

    already_deleted = Enrollments::RemoveService.call(id: enrollment.id)
    assert_equal [true, 404, ['enrollment_not_found']],
                 [already_deleted.failure?, already_deleted.status, already_deleted.errors]
  end
end
