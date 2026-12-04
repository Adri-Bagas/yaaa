class Room < Sequel::Model
  plugin :timestamps

  many_to_one :venue
  one_to_many :schedules

  dataset_module do
    def active
      where(deleted_at: nil)
    end
  end
end
