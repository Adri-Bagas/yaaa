# Teacher model
class Teacher < Sequel::Model
  many_to_one :user
  one_to_many :schedules

  def self.for_user(user_id)
    first(user_id: user_id, deleted_at: nil)
  end
end
