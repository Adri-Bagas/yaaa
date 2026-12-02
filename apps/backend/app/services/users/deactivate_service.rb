module Users
  class DeactivateService < Service
    include RoleAssignment

    def initialize(actor:, user:)
      @actor = actor
      @user  = user
    end

    private

    def perform
      return failure('forbidden', status: 403) unless @actor.has_role?('admin')
      return failure('cannot_deactivate_self', status: 422) if @actor.id == @user.id
      return failure('user_already_inactive', status: 409) unless @user.is_active && @user.deleted_at.nil?
      return failure('last_admin_required', status: 422) if @user.has_role?('admin') && last_admin?(@user)

      DB.transaction do
        @user.update(is_active: false, deleted_at: Time.now.utc)
        Device.active.where(user_id: @user.id).all.each(&:revoke!)
      end

      success(load_user_with_roles(@user), status: 200)
    end
  end
end
