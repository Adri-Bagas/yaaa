module Roles
  class CreateService < Service
    def initialize(name:, description: nil)
      @name        = name
      @description = description
    end

    private

    def perform
      normalized_name = @name.to_s.downcase.strip
      return failure("role_name_required", status: 422) if normalized_name.empty?
      return failure("role_already_exists", status: 409) if Role.where(name: normalized_name).any?

      attrs = { name: normalized_name }
      attrs[:description] = @description if Role.columns.include?(:description)

      role = Role.create(attrs)
      success(serialize(role), status: 201)
    rescue Sequel::UniqueConstraintViolation
      failure("role_already_exists", status: 409)
    end

    def serialize(role)
      data = { id: role.id, name: role.name }
      data[:description] = role.description if role.respond_to?(:description)
      data
    end
  end
end
