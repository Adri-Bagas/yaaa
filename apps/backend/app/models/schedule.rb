# Weekly class meeting of a study group
class Schedule < Sequel::Model
  one_to_many :attendances
  many_to_one :subject
  many_to_one :room
  many_to_one :teacher

  # day_of_week allows 0..7, so Sunday may be stored as 0 or 7
  def on?(date)
    day_of_week % 7 == date.wday
  end

  def window_on(date)
    AttendanceWindow.new(at(date, start_time), at(date, end_time))
  end

  def active_student_ids
    StudentEnrollment.where(study_group_id: study_group_id, status: 'active', deleted_at: nil).select_map(:student_id)
  end

  private

  def at(date, time)
    Time.new(date.year, date.month, date.day, time.hour, time.min, time.sec)
  end
end
