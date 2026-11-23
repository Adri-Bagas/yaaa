require 'minitest/autorun'
require_relative '../app/services/attendance_window'

class AttendanceWindowTest < Minitest::Test
  T = Time.new(2026, 11, 24, 7, 0)
  E = Time.new(2026, 11, 24, 8, 30)

  def window = AttendanceWindow.new(T, E)
  def at(minutes, from = T) = from + (minutes * 60)

  def test_before_window
    assert_nil window.status_at(at(-11))
  end

  def test_present_from_ten_minutes_before_until_start
    assert_equal :present, window.status_at(at(-10))
    assert_equal :present, window.status_at(T)
  end

  def test_late_for_first_fifteen_minutes
    assert_equal :late, window.status_at(at(1))
    assert_equal :late, window.status_at(at(15))
  end

  def test_closed_during_class
    assert_nil window.status_at(at(16))
    assert_nil window.status_at(at(-1, E))
  end

  def test_late_for_ten_minutes_after_end
    assert_equal :late, window.status_at(E)
    assert_equal :late, window.status_at(at(10, E))
  end

  def test_over_after_end_plus_ten
    assert_nil window.status_at(at(11, E))
    refute window.over?(at(10, E))
    assert window.over?(at(11, E))
  end

  def test_state
    assert_equal :upcoming, window.state_at(at(-11))
    assert_equal :open, window.state_at(at(-10))
    assert_equal :closed, window.state_at(at(16))
    assert_equal :open, window.state_at(E)
    assert_equal :over, window.state_at(at(11, E))
  end
end
