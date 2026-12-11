require_relative 'test_helper'
require 'set'

class AbsencePlanTest < Minitest::Test
  DATE = Date.new(2026, 12, 9)

  def test_plans_an_absent_row_for_every_enrolled_student_without_a_record
    rows = AbsencePlan.for(
      lessons: [{ schedule_id: 7, study_group_id: 3 }],
      enrolled: { 3 => [10, 11] },
      existing: Set.new,
      covered: Set.new,
      date: DATE
    )

    assert_equal [10, 11], rows.map { |row| row[:student_id] }
    assert rows.all? { |row| row[:schedule_id] == 7 }
    assert rows.all? { |row| row[:attendance_date] == DATE }
    assert rows.all? { |row| row[:status] == 'absent' }
  end

  def test_an_existing_record_is_left_alone
    rows = AbsencePlan.for(
      lessons: [{ schedule_id: 7, study_group_id: 3 }],
      enrolled: { 3 => [10, 11] },
      existing: Set[[7, 10]],
      covered: Set.new,
      date: DATE
    )

    assert_equal [11], rows.map { |row| row[:student_id] }
  end

  def test_an_accepted_request_hides_the_absence
    rows = AbsencePlan.for(
      lessons: [{ schedule_id: 7, study_group_id: 3 }],
      enrolled: { 3 => [10, 11] },
      existing: Set.new,
      covered: Set[10],
      date: DATE
    )

    assert_equal [11], rows.map { |row| row[:student_id] }
  end

  def test_students_of_another_group_are_not_touched
    rows = AbsencePlan.for(
      lessons: [{ schedule_id: 7, study_group_id: 3 }],
      enrolled: { 3 => [10], 4 => [11] },
      existing: Set.new,
      covered: Set.new,
      date: DATE
    )

    assert_equal [10], rows.map { |row| row[:student_id] }
  end

  def test_each_lesson_is_planned_on_its_own
    rows = AbsencePlan.for(
      lessons: [
        { schedule_id: 7, study_group_id: 3 },
        { schedule_id: 8, study_group_id: 3 }
      ],
      enrolled: { 3 => [10] },
      existing: Set[[7, 10]],
      covered: Set.new,
      date: DATE
    )

    assert_equal [{ student_id: 10, schedule_id: 8, attendance_date: DATE, status: 'absent' }], rows
  end

  def test_a_group_with_no_students_plans_nothing
    rows = AbsencePlan.for(
      lessons: [{ schedule_id: 7, study_group_id: 3 }],
      enrolled: {},
      existing: Set.new,
      covered: Set.new,
      date: DATE
    )

    assert_empty rows
  end
end
