require_relative 'test_helper'

class AttendanceRecapTest < Minitest::Test
  def test_percent_counts_present_and_late_only
    tally = AttendanceRecap.tally([
      row(:present), row(:present), row(:late), row(:absent)
    ])

    assert_equal 4, tally['total']
    assert_equal 75, tally['percent']
  end

  def test_percent_is_null_without_rows
    assert_nil AttendanceRecap.tally([])['percent']
  end

  def test_threshold_boundary
    refute AttendanceRecap.under_threshold?(AttendanceRecap.tally([row(:present)] * 3 + [row(:absent)]))
    assert AttendanceRecap.under_threshold?(AttendanceRecap.tally([row(:present)] * 7 + [row(:absent)] * 3))
    refute AttendanceRecap.under_threshold?(AttendanceRecap.tally([]))
  end

  def test_students_without_rows_get_zeros
    recap = AttendanceRecap.new([row(:present, student: 1)])
    tallies = recap.by_student([1, 2])

    assert_equal 1, tallies[1]['present']
    assert_equal 0, tallies[2]['total']
    assert_nil tallies[2]['percent']
  end

  def test_groups_by_subject_and_date
    rows = [
      row(:present, subject: 5, date: Date.new(2026, 12, 9)),
      row(:absent, subject: 5, date: Date.new(2026, 12, 9)),
      row(:sick, subject: 6, date: Date.new(2026, 12, 10))
    ]
    recap = AttendanceRecap.new(rows)

    assert_equal 2, recap.by_subject[5]['total']
    assert_equal 1, recap.by_subject[6]['total']
    assert_equal 2, recap.by_date[Date.new(2026, 12, 9)]['total']
  end

  private

  def row(status, student: 1, subject: 5, date: Date.new(2026, 12, 9))
    { student_id: student, schedule_id: 1, subject_id: subject, date: date, status: status.to_s }
  end
end
