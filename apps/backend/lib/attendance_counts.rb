# Pure counts for one lesson's roster.
#
# `statuses` maps student id to the recorded status; a student with no row is
# counted as `none`, which is what the teacher screen filters on.
class AttendanceCounts
  STATUSES = %w[present late excused sick absent none].freeze

  def self.for(student_ids:, statuses:)
    counts = STATUSES.to_h { |status| [status, 0] }
    student_ids.each do |id|
      status = statuses[id] || 'none'
      counts[status] += 1 if counts.key?(status)
    end

    { total: student_ids.size }.merge(counts.transform_keys(&:to_sym))
  end
end
