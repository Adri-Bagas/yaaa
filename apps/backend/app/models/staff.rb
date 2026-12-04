class Staff < Sequel::Model
  plugin :timestamps

  many_to_one :user

  dataset_module do
    def active
      where(deleted_at: nil)
    end
  end
end
