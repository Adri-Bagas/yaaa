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
    day_of_week == date.cwday
  end
end
