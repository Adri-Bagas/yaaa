# Pure tally for one student's recorded meetings of one lesson.
class AttendanceStats
  # TECH DEBT(configs): the attended status list belongs in the configs table.
  ATTENDED_STATUSES = %w[present late].freeze

  attr_reader :records

  def initialize(records)
    @records = records.to_a
  end

  def meetings
    records.size
  end

  def attended
    records.count { |record| ATTENDED_STATUSES.include?(record.status.to_s) }
  end

  # Null when no meeting has been recorded yet, matching the frontend.
  def percent
    return nil if meetings.zero?

    ((attended * 100.0) / meetings).round
  end

  def last_attended_at
    records
      .select { |record| ATTENDED_STATUSES.include?(record.status.to_s) }
      .map(&:attendance_date)
      .compact
      .max
      &.iso8601
  end

  def to_h
    {
      meetings: meetings,
      attended: attended,
      percent: percent,
      last_attended_at: last_attended_at
    }
  end
end
