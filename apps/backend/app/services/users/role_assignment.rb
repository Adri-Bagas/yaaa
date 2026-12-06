module Users
  # Shared role handling for user create/update services.
  module RoleAssignment
    private

    def normalize_role_names(value)
      Array(value).map { |name| name.to_s.downcase.strip }.reject(&:empty?).uniq
    end

    def missing_role_names(names)
      return [] if names.empty?

      names - Role.where(name: names).select_map(:name)
    end

    def sync_roles!(user, names)
      roles = Role.where(name: names).all
      UserRole.where(user_id: user.id).delete
      roles.each { |role| UserRole.create(user_id: user.id, role_id: role.id) }
    end

    def load_user_with_roles(user)
      User.eager(:roles).where(id: user.id).first
    end

    # True when the user is the only active account holding the admin role.
    def last_admin?(user)
      admin_role = Role.where(name: "admin").first
      return false unless admin_role

      other_admins = User.active
                         .where(id: UserRole.where(role_id: admin_role.id).select(:user_id))
                         .exclude(id: user.id)

      other_admins.count.zero?
    end
  end
end
