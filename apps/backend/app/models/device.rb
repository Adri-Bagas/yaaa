class Device < Sequel::Model(:user_devices)
  plugin :timestamps
  many_to_one :user

  dataset_module do
    def active
      where(deleted_at: nil).exclude(user_id: nil)
    end
  end

  def revoke!
    # Clear user_id so unique constraint on user_id allows re-enrolling a new device later
    update(user_id: nil, deleted_at: Time.now.utc)
  end
end