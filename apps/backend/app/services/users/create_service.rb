require "uri"

module Users
  class CreateService < Service
    include RoleAssignment

    MIN_PASSWORD_LENGTH = 8

    def initialize(name:, email:, password:, roles: nil)
      @name     = name
      @email    = email
      @password = password
      @roles    = roles
    end

    private

    def perform
      name  = @name.to_s.strip
      email = @email.to_s.strip.downcase

      return failure("name_required", status: 422) if name.empty?
      return failure("email_required", status: 422) if email.empty?
      return failure("invalid_email", status: 422) unless email.match?(URI::MailTo::EMAIL_REGEXP)
      return failure("password_too_short", status: 422) if @password.to_s.length < MIN_PASSWORD_LENGTH
      return failure("email_already_exists", status: 409) if User.where(email: email).any?
      return failure("roles_must_be_array", status: 422) unless @roles.nil? || @roles.is_a?(Array)

      role_names = normalize_role_names(@roles)
      return failure("unknown_roles", status: 422) if missing_role_names(role_names).any?

      user = nil
      DB.transaction do
        user = User.create(name: name, email: email, password: @password)
        sync_roles!(user, role_names)
      end

      success(load_user_with_roles(user), status: 201)
    rescue Sequel::UniqueConstraintViolation
      failure("email_already_exists", status: 409)
    end
  end
end
