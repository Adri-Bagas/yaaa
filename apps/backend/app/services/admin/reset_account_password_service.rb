module Admin
  # Resets an account password and revokes active devices so the next login requires enrollment.
  class ResetAccountPasswordService < Service
    MIN_PASSWORD_LENGTH = 8

    def initialize(id:, password:, user_model: User, device_model: Device, db: DB)
      @id           = id
      @password     = password
      @user_model   = user_model
      @device_model = device_model
      @db           = db
    end

    private

    def perform
      user = @user_model.where(id: @id).first
      return failure('account_not_found', status: 404) unless user

      password = @password.to_s
      return failure('password_too_short', status: 422) if password.length < MIN_PASSWORD_LENGTH

      @db.transaction do
        user.update(password: password)
        @device_model.active.where(user_id: user.id).all.each(&:revoke!)
      end

      success({}, status: 200)
    end
  end
end
