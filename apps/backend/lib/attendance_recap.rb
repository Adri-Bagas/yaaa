# Pure attendance arithmetic for a homeroom recap.
#
# Rows are hashes with :student_id, :schedule_id, :subject_id, :date and :status.
# Percent = (present + late) / recorded rows, the same rule the student app shows.
class AttendanceRecap
  THRESHOLD = 75
  STATUSES = %w[present late excused sick absent].freeze

  def self.percent(counts)
    total = counts.values_at(*STATUSES).sum
    total.zero? ? nil : (((counts['present'] + counts['late']) * 100.0) / total).round
  end

  def self.tally(rows)
    counts = STATUSES.to_h { |status| [status, 0] }
    rows.each { |row| counts[row[:status]] += 1 if counts.key?(row[:status]) }
    counts.merge('total' => rows.size, 'percent' => percent(counts))
  end

  # Null when no meeting has been recorded, so the screen can say "belum ada".
  def self.under_threshold?(tally)
    !tally['percent'].nil? && tally['percent'] < THRESHOLD
  end

  def initialize(rows)
    @rows = rows.to_a
  end

  # One tally per student id; students with no rows get zeros and a nil percent.
  def by_student(student_ids)
    grouped = @rows.group_by { |row| row[:student_id] }
    student_ids.to_h { |id| [id, self.class.tally(grouped.fetch(id, []))] }
  end

  def by_subject
    @rows.group_by { |row| row[:subject_id] }.transform_values { |rows| self.class.tally(rows) }
  end

  def by_date
    @rows.group_by { |row| row[:date] }.transform_values { |rows| self.class.tally(rows) }
  end
end
