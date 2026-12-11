require 'minitest/autorun'
require_relative '../lib/helpers/access_scope'

class AccessScopeTest < Minitest::Test
  FakeUser = Struct.new(:role_names, :teacher, :student)
  FakeTeacher = Struct.new(:id)
  FakeStudent = Struct.new(:current_study_group)
  FakeGroup = Struct.new(:id, :name)
  FakeSchedule = Struct.new(:teacher_id, :study_group_id)

  def test_student_roles
    user = FakeUser.new(['student'], nil, FakeStudent.new(nil))
    scope = Helpers::AccessScope.new(user, homeroom_groups: [], taught_group_ids: [])

    assert_equal ['student'], scope.roles
    assert scope.student?
    refute scope.teacher?
    refute scope.homeroom?
  end

  def test_admin_roles
    user = FakeUser.new(['admin'], nil, nil)
    scope = Helpers::AccessScope.new(user, homeroom_groups: [], taught_group_ids: [])

    assert_equal ['admin'], scope.roles
    assert scope.admin?
  end

  def test_teacher_roles_without_homeroom
    teacher = FakeTeacher.new(10)
    user = FakeUser.new(['teacher'], teacher, nil)
    scope = Helpers::AccessScope.new(user, homeroom_groups: [], taught_group_ids: [3])

    assert_equal ['teacher'], scope.roles
    assert scope.teacher?
    refute scope.homeroom?
    assert scope.reviews_group?(3)
    refute scope.reviews_group?(4)
  end

  def test_homeroom_role_is_derived
    teacher = FakeTeacher.new(10)
    group = FakeGroup.new(1, '7A')
    user = FakeUser.new(['teacher'], teacher, nil)
    scope = Helpers::AccessScope.new(user, homeroom_groups: [group], taught_group_ids: [1])

    assert_equal %w[teacher homeroom], scope.roles
    assert scope.homeroom?
    assert scope.homeroom_of?(1)
    assert scope.homeroom_of?(group)
    refute scope.homeroom_of?(2)
  end

  def test_manages_schedule
    teacher = FakeTeacher.new(10)
    user = FakeUser.new(['teacher'], teacher, nil)
    scope = Helpers::AccessScope.new(user, homeroom_groups: [], taught_group_ids: [])

    assert scope.manages_schedule?(FakeSchedule.new(10, 3))
    refute scope.manages_schedule?(FakeSchedule.new(11, 4))
  end

  def test_manages_schedule_of_a_group_they_are_wali_of
    teacher = FakeTeacher.new(10)
    group = FakeGroup.new(1, '7A')
    user = FakeUser.new(['teacher'], teacher, nil)
    scope = Helpers::AccessScope.new(user, homeroom_groups: [group], taught_group_ids: [])

    assert scope.manages_schedule?(FakeSchedule.new(11, 1))
    refute scope.manages_schedule?(FakeSchedule.new(11, 2))
  end

  def test_visible_and_homeroom_group_ids
    teacher = FakeTeacher.new(10)
    group = FakeGroup.new(1, '7A')
    user = FakeUser.new(['teacher'], teacher, nil)
    scope = Helpers::AccessScope.new(user, homeroom_groups: [group], taught_group_ids: [2, 3, 2])

    assert_equal [1], scope.homeroom_group_ids
    assert_equal [2, 3, 1], scope.visible_group_ids
  end

  def test_a_student_never_manages_a_schedule
    user = FakeUser.new(['student'], nil, FakeStudent.new(nil))
    scope = Helpers::AccessScope.new(user, homeroom_groups: [], taught_group_ids: [])

    refute scope.manages_schedule?(FakeSchedule.new(10, 3))
  end
end
