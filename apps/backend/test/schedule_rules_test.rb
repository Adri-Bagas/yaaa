require_relative 'test_helper'
require 'time'

class ScheduleRulesTest < PostgresTest
  def test_sunday_may_be_stored_as_seven_or_zero
    sunday = Date.new(2026, 12, 6)
    monday = Date.new(2026, 12, 7)

    assert schedule(day_of_week: 7).on?(sunday)
    assert schedule(day_of_week: 0).on?(sunday)
    assert schedule(day_of_week: 1).on?(monday)
    refute schedule(day_of_week: 1).on?(sunday)
  end

  def test_runs_on_matches_on
    monday = Date.new(2026, 12, 7)

    assert schedule(day_of_week: 1).runs_on?(monday)
    refute schedule(day_of_week: 2).runs_on?(monday)
  end

  def test_window_state_for_past_today_and_future_days
    date = Date.new(2026, 12, 7)
    lesson = schedule(day_of_week: 1, start_time: '07:00', end_time: '07:40')

    assert_equal 'over', lesson.window_state(date - 1, Time.new(2026, 12, 7, 7, 0))
    assert_equal 'upcoming', lesson.window_state(date + 1, Time.new(2026, 12, 7, 7, 0))
    assert_equal 'open', lesson.window_state(date, Time.new(2026, 12, 7, 6, 55))
    assert_equal 'closed', lesson.window_state(date, Time.new(2026, 12, 7, 7, 20))
    assert_equal 'over', lesson.window_state(date, Time.new(2026, 12, 7, 8, 0))
  end

  def test_periods_are_numbered_inside_each_group
    day = Date.new(2026, 12, 9)
    lessons = [
      lesson(id: 1, group: 7, at: '07:00'),
      lesson(id: 2, group: 8, at: '07:00'),
      lesson(id: 3, group: 7, at: '09:30'),
      lesson(id: 4, group: 8, at: '08:00')
    ]

    assert_equal({ 1 => 1, 3 => 2, 2 => 1, 4 => 2 }, Schedule.periods_on(lessons, day))
  end

  def test_periods_skip_lessons_that_do_not_run_on_the_date
    day = Date.new(2026, 12, 9)
    lessons = [
      lesson(id: 1, group: 7, at: '07:00'),
      lesson(id: 2, group: 7, at: '08:00', day_of_week: 2)
    ]

    assert_equal({ 1 => 1 }, Schedule.periods_on(lessons, day))
  end

  private

  def schedule(day_of_week:, start_time: '07:00', end_time: '07:40')
    Schedule.new(
      day_of_week: day_of_week,
      start_time: Time.parse("2026-12-07 #{start_time}"),
      end_time: Time.parse("2026-12-07 #{end_time}")
    )
  end

  def lesson(id:, group:, at:, day_of_week: 3)
    Schedule.load(
      id: id,
      study_group_id: group,
      day_of_week: day_of_week,
      start_time: Time.parse("2026-12-09 #{at}"),
      end_time: Time.parse("2026-12-09 #{at}") + 2400
    )
  end
end
