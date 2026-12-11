require_relative 'test_helper'

class StudentEnrollmentTest < PostgresTest
  def test_active_group_id_returns_the_enrolled_group
    year = create_academic_year
    group = create_group(academic_year: year)
    student = create_student
    create_enrollment(student: student, group: group, academic_year: year)

    assert_equal group.id, StudentEnrollment.active_group_id(student.id)
  end

  def test_active_group_id_ignores_removed_enrollments
    year = create_academic_year
    group = create_group(academic_year: year)
    student = create_student
    enrollment = create_enrollment(student: student, group: group, academic_year: year)
    enrollment.update(deleted_at: Time.now.utc)

    assert_nil StudentEnrollment.active_group_id(student.id)
  end
end
