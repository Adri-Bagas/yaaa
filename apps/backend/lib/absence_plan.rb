# Pure plan for the mark-absent job.
#
# One finished lesson gets an `absent` row for every enrolled student unless
# the student already has an active record for that lesson or an accepted
# request covers the date.
#
# `lessons` are hashes with :schedule_id and :study_group_id. `enrolled` maps a
# study group id to its student ids. `existing` is a set of
# [schedule_id, student_id] pairs and `covered` a set of student ids.
class AbsencePlan
  def self.for(lessons:, enrolled:, existing:, covered:, date:)
    lessons.flat_map do |lesson|
      schedule_id = lesson[:schedule_id]
      student_ids = enrolled.fetch(lesson[:study_group_id], [])

      student_ids
        .reject { |student_id| skipped?(schedule_id, student_id, existing, covered) }
        .map { |student_id| row(student_id, schedule_id, date) }
    end
  end

  def self.skipped?(schedule_id, student_id, existing, covered)
    covered.include?(student_id) || existing.include?([schedule_id, student_id])
  end
  private_class_method :skipped?

  def self.row(student_id, schedule_id, date)
    {
      student_id: student_id,
      schedule_id: schedule_id,
      attendance_date: date,
      status: 'absent'
    }
  end
  private_class_method :row
end
