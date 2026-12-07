module Accounts
  # Resets an account password and revokes active devices so the next login requires enrollment.
  class ResetPasswordService < Service
    MIN_LENGTH = 8

    def initialize(id:, password:)
      @id       = id
      @password = password
    end

    private

    def perform
      user = User.where(id: @id).first
      return failure('account_not_found', status: 404) unless user

      password = @password.to_s
      return failure('password_too_short', status: 422) if password.length < MIN_LENGTH

      DB.transaction do
        user.update(password: password)
        revoke_devices(user)
      end

      success({}, status: 200)
    end

    def revoke_devices(user)
      Device.active.where(user_id: user.id).all.each(&:revoke!)
    end
  end
end
