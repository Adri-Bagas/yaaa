require 'minitest/autorun'
require 'date'
require_relative '../app/services/attendance_recap'

class AttendanceRecapTest < Minitest::Test
  D1 = Date.new(2026, 11, 23)
  D2 = Date.new(2026, 11, 24)

  def row(student, status, subject: 1, date: D1) = { student_id: student, schedule_id: subject, subject_id: subject, date: date, status: status }

  def test_percent_counts_present_and_late_over_recorded_meetings
    t = AttendanceRecap.tally([row(1, 'present'), row(1, 'late'), row(1, 'sick'), row(1, 'absent')])
    assert_equal 50, t['percent']
    assert_equal 4, t['total']
    assert_equal 1, t['absent']
    assert_nil AttendanceRecap.tally([])['percent']
  end

  def test_by_student_includes_students_without_rows
    recap = AttendanceRecap.new([row(1, 'present')])
    result = recap.by_student([1, 2])
    assert_equal 100, result[1]['percent']
    assert_equal 0, result[2]['total']
    assert_nil result[2]['percent']
  end

  def test_threshold
    three_of_four = [row(1, 'present'), row(1, 'present'), row(1, 'present'), row(1, 'absent')]
    refute AttendanceRecap.under_threshold?(AttendanceRecap.tally(three_of_four)), '75% is not under 75%'
    assert AttendanceRecap.under_threshold?(AttendanceRecap.tally(three_of_four + [row(1, 'excused')]))
    refute AttendanceRecap.under_threshold?(AttendanceRecap.tally([])), 'no meetings yet is not a warning'
  end

  def test_by_subject_and_by_date
    recap = AttendanceRecap.new([row(1, 'present', subject: 1), row(2, 'absent', subject: 1, date: D2),
                                 row(1, 'late', subject: 2, date: D2)])
    assert_equal 50, recap.by_subject[1]['percent']
    assert_equal 100, recap.by_subject[2]['percent']
    assert_equal 2, recap.by_date[D2]['total']
  end
end
