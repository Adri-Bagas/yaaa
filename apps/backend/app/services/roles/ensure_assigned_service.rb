module Roles
  # Ensures a Role exists for role_name and assigns it to a user via UserRole.
  class EnsureAssignedService < Service
    def initialize(user_id:, role_name:, role_model: Role, user_role_model: UserRole)
      @user_id         = user_id
      @role_name       = role_name.to_s.downcase.strip
      @role_model      = role_model
      @user_role_model = user_role_model
    end

    private

    def perform
      return failure('role_name_required', status: 422) if @role_name.empty?

      role = @role_model.where(name: @role_name).first || @role_model.create(name: @role_name)
      user_role = @user_role_model.where(user_id: @user_id, role_id: role.id).first ||
                  @user_role_model.create(user_id: @user_id, role_id: role.id)

      success(user_role, status: 201)
    end
  end
end
