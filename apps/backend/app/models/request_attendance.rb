# A student's request to be excused or marked sick for one or more days
class RequestAttendance < Sequel::Model
  many_to_one :student
  many_to_one :closer, class: :User, key: :closed_by

  def self.locked(id)
    where(id: id, deleted_at: nil).for_update.first
  end

  # Accepted requests whose date range covers `date`
  def self.accepted_on(date)
    where(status: 'accepted', deleted_at: nil)
      .where(Sequel[:start_date] <= date)
      .where(Sequel.function(:coalesce, :end_date, :start_date) >= date)
  end

  def last_date
    end_date || start_date
  end

  def dates
    (start_date..last_date).to_a
  end
end
