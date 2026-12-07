module Roles
  # Ensures a Role exists for role_name and assigns it to a user via UserRole.
  class EnsureAssignedService < Service
    def initialize(user_id:, role_name:)
      @user_id   = user_id
      @role_name = role_name.to_s.downcase.strip
    end

    private

    def perform
      return failure('role_name_required', status: 422) if @role_name.empty?

      role = find_or_create_role
      user_role = find_or_create_user_role(role)

      success(user_role, status: 201)
    end

    def find_or_create_user_role(role)
      UserRole.where(user_id: @user_id, role_id: role.id).first ||
        UserRole.create(user_id: @user_id, role_id: role.id)
    rescue Sequel::UniqueConstraintViolation
      UserRole.where(user_id: @user_id, role_id: role.id).first
    end

    def find_or_create_role
      Role.where(name: @role_name).first || Role.create(name: @role_name)
    rescue Sequel::UniqueConstraintViolation
      Role.where(name: @role_name).first
    end
  end
end
