require "minitest/autorun"
require "date"
require_relative "../lib/attendance_stats"

class AttendanceStatsTest < Minitest::Test
  Record = Struct.new(:status, :attendance_date)

  def record(status, day)
    Record.new(status, Date.new(2026, 12, day))
  end

  def test_empty_list_has_null_percent_and_no_last_attendance
    stats = AttendanceStats.new([])

    assert_equal 0, stats.meetings
    assert_equal 0, stats.attended
    assert_nil stats.percent
    assert_nil stats.last_attended_at
  end

  def test_late_counts_as_attended
    stats = AttendanceStats.new([
                                  record("present", 1),
                                  record("late", 2),
                                  record("excused", 3),
                                  record("absent", 4)
                                ])

    assert_equal 4, stats.meetings
    assert_equal 2, stats.attended
    assert_equal 50, stats.percent
    assert_equal "2026-12-02", stats.last_attended_at
  end

  def test_percent_rounds_to_the_nearest_integer
    stats = AttendanceStats.new([
                                  record("present", 1),
                                  record("absent", 2),
                                  record("absent", 3)
                                ])

    assert_equal 33, stats.percent
  end

  def test_last_attended_ignores_non_attended_records
    stats = AttendanceStats.new([
                                  record("present", 1),
                                  record("sick", 5),
                                  record("absent", 6)
                                ])

    assert_equal "2026-12-01", stats.last_attended_at
  end

  def test_to_h_matches_the_api_shape
    stats = AttendanceStats.new([record("present", 1)])

    assert_equal(
      { meetings: 1, attended: 1, percent: 100, last_attended_at: "2026-12-01" },
      stats.to_h
    )
  end
end
