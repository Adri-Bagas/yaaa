require_relative 'test_helper'

class AttendanceCountsTest < Minitest::Test
  def test_counts_every_enrolled_student
    counts = AttendanceCounts.for(
      student_ids: [1, 2, 3, 4],
      statuses: { 1 => 'present', 2 => 'late', 4 => 'absent' }
    )

    assert_equal 4, counts[:total]
    assert_equal 1, counts[:present]
    assert_equal 1, counts[:late]
    assert_equal 1, counts[:absent]
    assert_equal 1, counts[:none]
    assert_equal 0, counts[:sick]
  end

  def test_an_empty_roster_has_zero_counts
    counts = AttendanceCounts.for(student_ids: [], statuses: {})

    assert_equal 0, counts[:total]
    assert_equal 0, counts[:none]
  end

  def test_an_unknown_status_is_not_counted
    counts = AttendanceCounts.for(student_ids: [1], statuses: { 1 => 'cancelled' })

    assert_equal 0, counts[:present]
    assert_equal 0, counts[:none]
  end
end
