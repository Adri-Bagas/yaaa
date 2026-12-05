require 'uri'

module Users
  # Validates credentials/identity fields and creates a User record.
  class ProvisionService < Service
    MIN_PASSWORD_LENGTH = 8

    def initialize(name:, email:, password:, user_model: User)
      @name       = name
      @email      = email
      @password   = password
      @user_model = user_model
    end

    private

    def perform
      name = @name.to_s.strip
      return failure('name_required', status: 422) if name.empty?

      email = @email.to_s.strip.downcase
      return failure('email_required', status: 422) if email.empty?
      return failure('invalid_email', status: 422) unless email.match?(URI::MailTo::EMAIL_REGEXP)
      return failure('email_already_exists', status: 409) if @user_model.where(email: email).any?

      password = @password.to_s
      return failure('password_too_short', status: 422) if password.length < MIN_PASSWORD_LENGTH

      user = @user_model.create(name: name, email: email, password: password)
      success(user, status: 201)
    rescue Sequel::UniqueConstraintViolation
      failure('email_already_exists', status: 409)
    end
  end
end
