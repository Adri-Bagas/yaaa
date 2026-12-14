module Accounts
  # Activates or deactivates an account while protecting self-deactivation and the last active admin.
  class SetActiveService < Service
    def initialize(id:, actor:, is_active:)
      @id        = id
      @actor     = actor
      @is_active = is_active
    end

    private

    def perform
      user = User.eager(:roles).where(id: @id).first
      return failure('account_not_found', status: 404) unless user
      return failure('invalid_is_active', status: 422) unless @is_active == true || @is_active == false

      if @is_active == false
        return failure('cannot_deactivate_self', status: 422) if @actor && user.id == @actor.id
        return failure('last_admin_required', status: 422) if user.has_role?('admin') && last_active_admin?(user)

        DB.transaction do
          user.update(is_active: false, deleted_at: Time.now.utc)
          revoke_devices(user)
        end
      else
        DB.transaction do
          user.update(is_active: true, deleted_at: nil)
        end
      end

      Helpers::CommsEventEmitter.emit('user.active_changed', { user_id: user.id, is_active: @is_active })
      success(AccountSerializer.render_as_hash(user), status: 200)
    end

    def revoke_devices(user)
      Device.active.where(user_id: user.id).all.each(&:revoke!)
    end

    def last_active_admin?(user)
      admin_role = Role.where(name: 'admin').first
      return false unless admin_role

      admin_user_ids = UserRole.where(role_id: admin_role.id).select(:user_id)
      User.active.where(id: admin_user_ids).exclude(id: user.id).count.zero?
    end
  end
end
