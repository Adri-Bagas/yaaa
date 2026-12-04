class Venue < Sequel::Model
  plugin :timestamps

  one_to_many :rooms

  dataset_module do
    def active
      where(deleted_at: nil)
    end
  end
end
