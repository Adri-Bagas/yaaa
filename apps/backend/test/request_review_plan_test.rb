require_relative 'test_helper'

class RequestReviewPlanTest < Minitest::Test
  def test_plan_never_overwrites_a_real_check_in
    lessons = [[1, date], [2, date], [3, date], [4, date], [5, date]]
    existing = {
      [1, date] => nil,
      [2, date] => 'absent',
      [3, date] => 'present',
      [4, date] => 'late',
      [5, date] => 'sick'
    }

    plan = RequestReviewPlan.for(lessons: lessons, existing: existing)

    assert_equal [[1, date]], plan[:insert]
    assert_equal [[2, date]], plan[:overwrite]
    assert_equal [[3, date], [4, date], [5, date]], plan[:keep]
  end

  def test_an_empty_plan_when_there_are_no_lessons
    plan = RequestReviewPlan.for(lessons: [], existing: {})

    assert_equal({ insert: [], overwrite: [], keep: [] }, plan)
  end

  private

  def date
    @date ||= Date.new(2026, 12, 9)
  end
end
