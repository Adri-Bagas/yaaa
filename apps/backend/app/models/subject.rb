class Subject < Sequel::Model
  plugin :timestamps

  one_to_many :schedules

  dataset_module do
    def active
      where(deleted_at: nil)
    end
  end
end
