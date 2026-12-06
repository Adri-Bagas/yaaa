module Roles
  class AssignService < Service
    def initialize(user_id:, role_name:)
      @user_id   = user_id
      @role_name = role_name.to_s.downcase.strip
    end

    private

    def perform
      user = User.active.where(id: @user_id).first
      return failure("user_not_found", status: 404) unless user

      role = Role.where(name: @role_name).first
      return failure("role_not_found", status: 404) unless role

      UserRole.find_or_create(user_id: user.id, role_id: role.id)

      success({ user_id: user.id, roles: user.reload.role_names }, status: 200)
    end
  end
end
