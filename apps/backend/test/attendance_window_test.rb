require "minitest/autorun"
require "date"
require_relative "../lib/attendance_window"

class AttendanceWindowTest < Minitest::Test
  DATE = Date.new(2026, 12, 5)

  def at(hour, minute, second = 0)
    Time.new(2026, 12, 5, hour, minute, second, "+07:00")
  end

  def window
    AttendanceWindow.new(
      starts_at: at(8, 0),
      ends_at: at(9, 0),
      now: at(8, 0)
    )
  end

  def test_upcoming_before_open
    assert_equal :upcoming, window.state_at(at(7, 49, 59))
    assert_nil window.status_at(at(7, 49, 59))
  end

  def test_opens_exactly_ten_minutes_before_start
    assert_equal :open, window.state_at(at(7, 50))
    assert_equal "present", window.status_at(at(7, 50))
  end

  def test_present_until_start
    assert_equal :open, window.state_at(at(7, 59, 59))
    assert_equal "present", window.status_at(at(7, 59, 59))
  end

  def test_late_at_exact_start
    assert_equal :open, window.state_at(at(8, 0))
    assert_equal "late", window.status_at(at(8, 0))
  end

  def test_late_until_fifteen_minutes_after_start
    assert_equal :open, window.state_at(at(8, 14, 59))
    assert_equal "late", window.status_at(at(8, 14, 59))
  end

  def test_closed_at_exact_fifteen_minutes_after_start
    assert_equal :closed, window.state_at(at(8, 15))
    assert_nil window.status_at(at(8, 15))
  end

  def test_closed_during_lesson
    assert_equal :closed, window.state_at(at(8, 30))
    assert_nil window.status_at(at(8, 30))
  end

  def test_reopens_at_exact_end
    assert_equal :open, window.state_at(at(9, 0))
    assert_equal "late", window.status_at(at(9, 0))
  end

  def test_late_until_ten_minutes_after_end
    assert_equal :open, window.state_at(at(9, 9, 59))
    assert_equal "late", window.status_at(at(9, 9, 59))
  end

  def test_over_at_exact_ten_minutes_after_end
    assert_equal :over, window.state_at(at(9, 10))
    assert_nil window.status_at(at(9, 10))
  end

  def test_short_lesson_reopens_at_end_without_a_closed_gap
    short = AttendanceWindow.new(
      starts_at: at(8, 0),
      ends_at: at(8, 10),
      now: at(8, 5)
    )

    assert_equal :open, short.state_at(at(8, 5))
    assert_equal "late", short.status_at(at(8, 5))
    assert_equal :open, short.state_at(at(8, 12))
    assert_equal "late", short.status_at(at(8, 12))
    assert_equal :over, short.state_at(at(8, 20))
  end

  def test_for_uses_the_date_and_local_offset
    built = AttendanceWindow.for(
      date: DATE,
      start_time: Time.new(2000, 1, 1, 8, 0),
      end_time: Time.new(2000, 1, 1, 9, 0),
      now: at(8, 0)
    )

    assert_equal Time.new(2026, 12, 5, 8, 0, 0, "+07:00"), built.starts_at
    assert_equal Time.new(2026, 12, 5, 9, 0, 0, "+07:00"), built.ends_at
  end

  def test_past_and_future_dates_are_naturally_over_and_upcoming
    past = AttendanceWindow.for(
      date: Date.new(2026, 12, 4),
      start_time: Time.new(2000, 1, 1, 8, 0),
      end_time: Time.new(2000, 1, 1, 9, 0),
      now: at(8, 0)
    )
    future = AttendanceWindow.for(
      date: Date.new(2026, 12, 6),
      start_time: Time.new(2000, 1, 1, 8, 0),
      end_time: Time.new(2000, 1, 1, 9, 0),
      now: at(8, 0)
    )

    assert_equal :over, past.state
    assert_equal :upcoming, future.state
  end
end
