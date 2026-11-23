# Check-in window for one class meeting.
#
#   T-10 .. T       present
#   T    .. T+15    late
#   T+15 .. E       closed
#   E    .. E+10    late
#   after E+10      absent (set by the attendance:mark_absent task)
class AttendanceWindow
  BEFORE_START = 10 * 60
  LATE_AFTER_START = 15 * 60
  AFTER_END = 10 * 60

  attr_reader :start_at, :end_at

  def initialize(start_at, end_at)
    @start_at = start_at
    @end_at = end_at
  end

  # Returns :present, :late, or nil when check-in is not allowed at `time`.
  def status_at(time)
    return :present if time.between?(start_at - BEFORE_START, start_at)
    return :late if time > start_at && time <= start_at + LATE_AFTER_START
    return :late if time.between?(end_at, end_at + AFTER_END)

    nil
  end

  # Returns :upcoming, :open, :closed (mid-class gap) or :over.
  def state_at(time)
    return :over if over?(time)
    return :upcoming if time < start_at - BEFORE_START

    status_at(time) ? :open : :closed
  end

  def over?(time)
    time > end_at + AFTER_END
  end
end
