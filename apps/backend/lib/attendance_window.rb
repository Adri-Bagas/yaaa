# Pure value object for the check-in window of one lesson on one date.
#
# The server clock is the only clock. A window opens 10 minutes before the
# lesson, stays open until 15 minutes after the start (present, then late),
# closes during the lesson, reopens when the lesson ends for 10 minutes of
# late check-in, and is over after that.
class AttendanceWindow
  # TECH DEBT(configs): these window rules are policy and belong in the
  # configs table, not code.
  OPEN_BEFORE_SECONDS = 10 * 60
  LATE_AFTER_START_SECONDS = 15 * 60
  LATE_AFTER_END_SECONDS = 10 * 60

  attr_reader :starts_at, :ends_at, :now

  # Builds a window for a calendar date and the schedule's time-only columns.
  # The offset comes from +now+ so a caller can pass a fixed clock in tests.
  def self.for(date:, start_time:, end_time:, now: Time.now)
    offset = now.utc_offset
    starts_at = Time.new(date.year, date.month, date.day,
                         start_time.hour, start_time.min, start_time.sec, offset)
    ends_at = Time.new(date.year, date.month, date.day,
                       end_time.hour, end_time.min, end_time.sec, offset)
    new(starts_at: starts_at, ends_at: ends_at, now: now)
  end

  def initialize(starts_at:, ends_at:, now: Time.now)
    @starts_at = starts_at
    @ends_at = ends_at
    @now = now
  end

  def opens_at
    starts_at - OPEN_BEFORE_SECONDS
  end

  def late_closes_at
    starts_at + LATE_AFTER_START_SECONDS
  end

  def over_at
    ends_at + LATE_AFTER_END_SECONDS
  end

  def state
    state_at(now)
  end

  def status
    status_at(now)
  end

  def open?
    state == :open
  end

  # upcoming | open | closed | over
  def state_at(time)
    return :upcoming if time < opens_at
    return :open if time < starts_at
    # A short lesson may end before the normal late window closes. In that
    # case the lesson reopens at its end instead of staying closed.
    return :open if time < late_closes_at && time < ends_at
    return :closed if time < ends_at
    return :open if time < over_at

    :over
  end

  # present before the lesson starts, late after it starts. nil when the
  # window gives no check-in status.
  def status_at(time)
    return unless state_at(time) == :open

    time < starts_at ? 'present' : 'late'
  end
end
