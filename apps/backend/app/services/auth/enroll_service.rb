require "base64"
require "ed25519"

module Auth
  class EnrollService < Service
    def initialize(bearer_token:, device_id:, public_key:, device_name: nil)
      @bearer_token = bearer_token
      @device_id    = device_id
      @public_key   = public_key
      @device_name  = device_name
    end

    private

    def perform
      user_id = Helpers::TokenStore.consume_enrollment(@bearer_token)
      return failure("invalid_or_expired_enrollment_token", status: 401) unless user_id

      return failure("device_id_required", status: 422) if @device_id.to_s.strip.empty?
      return failure("public_key_required", status: 422) if @public_key.to_s.empty?

      user = User.active.where(id: user_id.to_i).first
      return failure("user_not_found", status: 404) unless user

      if Device.active.where(user_id: user.id).any?
        return failure("user_already_has_bound_device", status: 409)
      end

      raw_key = Base64.strict_decode64(@public_key.to_s)
      Ed25519::VerifyKey.new(raw_key)

      now = Time.now.utc
      device = nil
      DB.transaction do
        device = Device.create(
          user_id:      user.id,
          uid:          @device_id.to_s.strip,
          public_key:   @public_key,
          device_name:  @device_name.to_s.strip.empty? ? "Unknown Device" : @device_name.to_s.strip,
          last_used_at: now
        )
        user.update(last_login_at: now)
      end

      jwt = Helpers::JwtHelper.issue(user: user, device: device)
      success({ token: jwt, device_uid: device.uid }, status: 201)
    rescue ArgumentError
      failure("invalid_ed25519_public_key", status: 422)
    rescue Sequel::UniqueConstraintViolation
      failure("device_or_key_already_exists", status: 409)
    end
  end
end