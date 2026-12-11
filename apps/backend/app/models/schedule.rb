class Schedule < Sequel::Model
  plugin :timestamps

  many_to_one :study_group
  many_to_one :room
  many_to_one :subject
  many_to_one :teacher
  one_to_many :attendances

  dataset_module do
    def active
      where(deleted_at: nil)
    end

    def for_day(day)
      where(day_of_week: day)
    end
  end

  def runs_on?(date)
    on?(date)
  end

  # day_of_week is stored 1..7 (7 = Sunday) but 0 for Sunday is accepted too,
  # because the API speaks the JavaScript form at the edge.
  def on?(date)
    day_of_week % 7 == date.wday
  end

  def window_on(date, now: Time.now)
    AttendanceWindow.for(
      date: date,
      start_time: start_time,
      end_time: end_time,
      now: now
    )
  end

  # upcoming | open | closed | over, as seen at `now`. Past days are over and
  # future days are upcoming, whatever the clock says.
  def window_state(date, now = Time.now)
    return 'over' if date < now.to_date
    return 'upcoming' if date > now.to_date

    window_on(date, now: now).state.to_s
  end

  # Jam ke-N of the lessons that run on `date`, numbered inside each study
  # group's own day so students and teachers see the same period number.
  # Returns { schedule_id => period }.
  def self.periods_on(schedules, date)
    schedules
      .select { |schedule| schedule.on?(date) }
      .group_by(&:study_group_id)
      .flat_map do |_group_id, lessons|
        lessons.sort_by { |schedule| schedule.start_time }.each_with_index.map do |schedule, index|
          [schedule.id, index + 1]
        end
      end
      .to_h
  end
end
