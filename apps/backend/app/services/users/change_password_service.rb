module Users
  class ChangePasswordService < Service
    MIN_PASSWORD_LENGTH = 8

    def initialize(actor:, user:, current_password: nil, new_password:)
      @actor            = actor
      @user             = user
      @current_password = current_password
      @new_password     = new_password
    end

    private

    def perform
      self_change = @actor.id == @user.id
      admin       = @actor.has_role?('admin')

      return failure('forbidden', status: 403) unless self_change || admin

      if self_change
        return failure('current_password_required', status: 422) if @current_password.to_s.empty?
        return failure('invalid_current_password', status: 401) unless @user.check_password(@current_password)
      end

      return failure('password_too_short', status: 422) if @new_password.to_s.length < MIN_PASSWORD_LENGTH
      return failure('password_unchanged', status: 422) if @user.check_password(@new_password)

      DB.transaction do
        @user.update(password: @new_password)
        # An admin reset is a recovery action; force the old device to re-enroll.
        Device.active.where(user_id: @user.id).all.each(&:revoke!) unless self_change
      end

      success(@user, status: 200)
    end
  end
end
