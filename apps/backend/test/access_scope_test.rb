require 'minitest/autorun'
require_relative '../app/services/access_scope'

class AccessScopeTest < Minitest::Test
  Lesson = Struct.new(:teacher_id, :study_group_id)

  def teacher = AccessScope.new(user_id: 1, teacher_id: 10, taught_group_ids: [1, 2], homeroom_group_ids: [3])
  def student = AccessScope.new(user_id: 2, student_id: 20)
  def admin = AccessScope.new(user_id: 3, admin: true)

  def test_roles
    assert_equal %w[teacher homeroom], teacher.roles
    assert_equal %w[student], student.roles
    assert_equal %w[admin], admin.roles
    assert_equal %w[teacher], AccessScope.new(user_id: 4, teacher_id: 11, taught_group_ids: [1]).roles
  end

  def test_manages_own_lessons_and_lessons_of_homeroom_group
    assert teacher.manages_schedule?(Lesson.new(10, 1))
    assert teacher.manages_schedule?(Lesson.new(99, 3)), 'wali kelas manages every lesson of their group'
    refute teacher.manages_schedule?(Lesson.new(99, 1)), 'teaching a group is not enough for another teacher\'s lesson'
    refute teacher.manages_schedule?(Lesson.new(99, 4))
  end

  def test_students_and_admins_manage_no_lessons
    refute student.manages_schedule?(Lesson.new(10, 1))
    refute admin.manages_schedule?(Lesson.new(10, 1))
  end

  def test_reviews_requests_from_taught_and_homeroom_groups_only
    assert teacher.reviews_group?(1)
    assert teacher.reviews_group?(3)
    refute teacher.reviews_group?(4)
    refute teacher.reviews_group?(nil), 'a student without an active kelas belongs to nobody'
    refute student.reviews_group?(1)
  end

  def test_homeroom_only_for_own_group
    assert teacher.homeroom_of?(3)
    refute teacher.homeroom_of?(1)
  end
end
