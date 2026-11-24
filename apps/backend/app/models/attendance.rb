# One student's attendance at one schedule on one date
class Attendance < Sequel::Model
  STATUSES = %w[present late excused sick absent].freeze

  many_to_one :student
  many_to_one :schedule
  one_to_many :corrections, class: :AttendanceCorrection, order: Sequel.desc(:created_at)

  # The row for (student, schedule, date), locked for the current transaction
  def self.locked(student_id:, schedule_id:, date:)
    where(student_id: student_id, schedule_id: schedule_id, attendance_date: date).for_update.first
  end

  # Existing rows for one student across a set of schedules and dates
  def self.for_student(student_id:, schedule_ids:, dates:)
    where(student_id: student_id, schedule_id: schedule_ids, attendance_date: dates).all
  end
end
