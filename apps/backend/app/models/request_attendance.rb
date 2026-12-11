class RequestAttendance < Sequel::Model
  plugin :timestamps

  many_to_one :student
  many_to_one :closed_by_user, class: :User, key: :closed_by
  one_to_many :attendances

  dataset_module do
    def active
      where(deleted_at: nil)
    end
  end

  # The last day covered by the request (end_date is optional).
  def last_date
    end_date || start_date
  end

  def dates
    (start_date..last_date).to_a
  end
end
