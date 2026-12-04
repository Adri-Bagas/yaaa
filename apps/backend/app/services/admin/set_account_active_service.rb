module Admin
  # Activates or deactivates an account while protecting self-deactivation and the last active admin.
  class SetAccountActiveService < Service
    def initialize(
      id:,
      actor:,
      is_active:,
      user_model: User,
      role_model: Role,
      user_role_model: UserRole,
      device_model: Device,
      db: DB,
      serializer: Admin::AccountSerializer
    )
      @id              = id
      @actor           = actor
      @is_active       = is_active
      @user_model      = user_model
      @role_model      = role_model
      @user_role_model = user_role_model
      @device_model    = device_model
      @db              = db
      @serializer      = serializer
    end

    private

    def perform
      user = @user_model.eager(:roles).where(id: @id).first
      return failure('account_not_found', status: 404) unless user
      return failure('invalid_is_active', status: 422) unless @is_active == true || @is_active == false

      if @is_active == false
        return failure('cannot_deactivate_self', status: 422) if @actor && user.id == @actor.id
        return failure('last_admin_required', status: 422) if user.has_role?('admin') && last_active_admin?(user)

        @db.transaction do
          user.update(is_active: false, deleted_at: Time.now.utc)
          @device_model.active.where(user_id: user.id).all.each(&:revoke!)
        end
      else
        @db.transaction do
          user.update(is_active: true, deleted_at: nil)
        end
      end

      success(@serializer.render_as_hash(user), status: 200)
    end

    def last_active_admin?(user)
      admin_role = @role_model.where(name: 'admin').first
      return false unless admin_role

      admin_user_ids = @user_role_model.where(role_id: admin_role.id).select(:user_id)
      @user_model.active.where(id: admin_user_ids).exclude(id: user.id).count.zero?
    end
  end
end
