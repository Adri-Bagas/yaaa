# Weekly class meeting of a study group
class Schedule < Sequel::Model
  one_to_many :attendances
  many_to_one :subject
  many_to_one :room
  many_to_one :teacher
  many_to_one :study_group

  dataset_module do
    def live
      where(deleted_at: nil)
    end
  end

  def self.find_live(id)
    live.first(id: id)
  end

  # Live schedules of one study group
  def self.for_group(study_group_id)
    live.where(study_group_id: study_group_id).all
  end

  # Jam ke-N of each lesson on `date`, counted within its own study group's day (matches the student app)
  def self.periods_on(group_ids, date)
    live.where(study_group_id: group_ids).order(:start_time).all
        .select { |s| s.on?(date) }
        .group_by(&:study_group_id)
        .flat_map { |_, lessons| lessons.each_with_index.map { |s, i| [s.id, i + 1] } }
        .to_h
  end

  # day_of_week allows 0..7, so Sunday may be stored as 0 or 7
  def on?(date)
    day_of_week % 7 == date.wday
  end

  def window_on(date)
    AttendanceWindow.new(at(date, start_time), at(date, end_time))
  end

  # The window state on `date` as seen at `now`: past days are over, future days upcoming
  def window_state(date, now)
    return 'over' if date < now.to_date
    return 'upcoming' if date > now.to_date

    window_on(date).state_at(now).to_s
  end

  def active_student_ids
    StudentEnrollment.active.where(study_group_id: study_group_id).select_map(:student_id)
  end

  private

  def at(date, time)
    Time.new(date.year, date.month, date.day, time.hour, time.min, time.sec)
  end
end
