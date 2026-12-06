module Accounts
  # Resets an account password and revokes active devices so the next login requires enrollment.
  class ResetPasswordService < Service
    # TODO: Configure default password via environment/settings later
    def self.call(
      id:,
      password: nil,
      min_length: 8,
      default_password: 'password123',
      user_model: User,
      device_model: Device,
      db: DB
    )
      new(
        id: id,
        password: password.nil? ? default_password : password,
        min_length: min_length,
        user_model: user_model,
        device_model: device_model,
        db: db
      ).call
    end

    def initialize(id:, password:, min_length: 8, user_model: User, device_model: Device, db: DB)
      @id           = id
      @password     = password
      @min_length   = min_length
      @user_model   = user_model
      @device_model = device_model
      @db           = db
    end

    private

    def perform
      user = @user_model.where(id: @id).first
      return failure('account_not_found', status: 404) unless user

      password = @password.to_s
      return failure('password_too_short', status: 422) if password.length < @min_length

      @db.transaction do
        user.update(password: password)
        @device_model.active.where(user_id: user.id).all.each(&:revoke!)
      end

      success({}, status: 200)
    end
  end
end
