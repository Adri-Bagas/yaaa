# Pure attendance arithmetic for a homeroom recap. Rows are hashes with
# :student_id, :schedule_id, :subject_id, :date and :status.
#
# Percent = (present + late) / recorded meetings, the same rule the student app shows.
class AttendanceRecap
  THRESHOLD = 75
  STATUSES = %w[present late excused sick absent].freeze

  def self.percent(counts)
    total = counts.values_at(*STATUSES).sum
    total.zero? ? nil : ((counts['present'] + counts['late']) * 100.0 / total).round
  end

  def self.tally(rows)
    counts = STATUSES.to_h { |s| [s, 0] }
    rows.each { |r| counts[r[:status]] += 1 if counts.key?(r[:status]) }
    counts.merge('total' => rows.size, 'percent' => percent(counts))
  end

  def initialize(rows)
    @rows = rows
  end

  # One tally per student id in `student_ids` (students with no rows get zeros and a nil percent),
  # students under the threshold first, then by percent ascending
  def by_student(student_ids)
    grouped = @rows.group_by { |r| r[:student_id] }
    student_ids.to_h { |id| [id, self.class.tally(grouped.fetch(id, []))] }
  end

  def by_subject
    @rows.group_by { |r| r[:subject_id] }.transform_values { |rows| self.class.tally(rows) }
  end

  def by_date
    @rows.group_by { |r| r[:date] }.transform_values { |rows| self.class.tally(rows) }
  end

  def self.under_threshold?(tally)
    !tally['percent'].nil? && tally['percent'] < THRESHOLD
  end
end
