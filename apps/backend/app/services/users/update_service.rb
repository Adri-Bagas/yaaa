require 'uri'

module Users
  class UpdateService < Service
    include RoleAssignment

    UPDATABLE_FIELDS = %w[name email is_active roles].freeze
    SELF_UPDATABLE_FIELDS = %w[name].freeze

    def initialize(actor:, user:, attributes:)
      @actor      = actor
      @user       = user
      @attributes = attributes || {}
    end

    private

    def perform
      provided = @attributes.keys & UPDATABLE_FIELDS
      return failure('no_updatable_fields', status: 422) if provided.empty?

      self_edit = @actor.id == @user.id
      admin     = @actor.has_role?('admin')

      return failure('forbidden', status: 403) unless self_edit || admin

      if self_edit && !admin
        return failure('field_requires_admin', status: 403) unless (provided - SELF_UPDATABLE_FIELDS).empty?
      end

      if provided.include?('is_active') && !booleanish?(@attributes['is_active'])
        return failure('invalid_is_active', status: 422)
      end

      if self_edit && provided.include?('is_active') && !truthy?(@attributes['is_active'])
        return failure('cannot_deactivate_self', status: 422)
      end

      name = provided.include?('name') ? @attributes['name'].to_s.strip : @user.name
      return failure('name_required', status: 422) if name.empty?

      email = provided.include?('email') ? @attributes['email'].to_s.strip.downcase : @user.email
      return failure('email_required', status: 422) if email.empty?
      return failure('invalid_email', status: 422) unless email.match?(URI::MailTo::EMAIL_REGEXP)

      if email != @user.email && User.where(email: email).exclude(id: @user.id).any?
        return failure('email_already_exists', status: 409)
      end

      role_names = nil
      if provided.include?('roles')
        return failure('roles_must_be_array', status: 422) unless @attributes['roles'].is_a?(Array)

        role_names = normalize_role_names(@attributes['roles'])
        return failure('unknown_roles', status: 422) if missing_role_names(role_names).any?

        if @user.has_role?('admin') && !role_names.include?('admin') && last_admin?(@user)
          return failure('last_admin_required', status: 422)
        end
      end

      DB.transaction do
        attrs = { name: name, email: email }

        if provided.include?('is_active')
          active = truthy?(@attributes['is_active'])
          attrs[:is_active] = active
          attrs[:deleted_at] = active ? nil : Time.now.utc
        end

        @user.update(attrs)
        sync_roles!(@user, role_names) if role_names

        if attrs[:is_active] == false
          Device.active.where(user_id: @user.id).all.each(&:revoke!)
        end
      end

      success(load_user_with_roles(@user), status: 200)
    rescue Sequel::UniqueConstraintViolation
      failure('email_already_exists', status: 409)
    end

    def booleanish?(value)
      [true, false, 'true', 'false'].include?(value)
    end

    def truthy?(value)
      value == true || value.to_s.casecmp('true').zero?
    end
  end
end
