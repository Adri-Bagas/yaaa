require_relative 'test_helper'

class RequestAttendanceTest < PostgresTest
  def test_dates_cover_an_explicit_range
    request = RequestAttendance.new(
      start_date: Date.new(2026, 12, 8),
      end_date: Date.new(2026, 12, 10)
    )

    assert_equal Date.new(2026, 12, 10), request.last_date
    assert_equal [Date.new(2026, 12, 8), Date.new(2026, 12, 9), Date.new(2026, 12, 10)], request.dates
  end

  def test_dates_fall_back_to_the_start_date
    request = RequestAttendance.new(start_date: Date.new(2026, 12, 8))

    assert_equal Date.new(2026, 12, 8), request.last_date
    assert_equal [Date.new(2026, 12, 8)], request.dates
  end
end
