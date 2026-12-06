require "base64"
require "ed25519"

module Auth
  class VerifyDeviceService < Service
    CLOCK_SKEW = 30 # seconds

    def initialize(device_id:, timestamp:, signature:)
      @device_id = device_id
      @timestamp = timestamp
      @signature = signature
    end

    private

    def perform
      return failure("device_id_required", status: 422) if @device_id.to_s.strip.empty?
      return failure("signature_required", status: 422) if @signature.to_s.empty?

      begin
        ts = Integer(@timestamp)
      rescue ArgumentError, TypeError
        return failure("invalid_timestamp", status: 422)
      end

      return failure("stale_timestamp", status: 401) if (Time.now.to_i - ts).abs > CLOCK_SKEW

      user_id, nonce = Helpers::TokenStore.consume_challenge(@device_id)
      return failure("invalid_or_expired_nonce", status: 401) unless nonce

      user_id = user_id.to_i

      device = Device.active.where(user_id: user_id, uid: @device_id).first
      return failure("device_not_active", status: 401) unless device

      user = User.active.where(id: user_id).first
      return failure("user_inactive", status: 401) unless user

      verify_key = Ed25519::VerifyKey.new(Base64.strict_decode64(device.public_key))
      sig_bytes  = Base64.strict_decode64(@signature.to_s)
      payload    = "#{nonce}:#{@device_id}:#{ts}"

      verify_key.verify(sig_bytes, payload)

      now = Time.now.utc
      DB.transaction do
        device.update(last_used_at: now)
        user.update(last_login_at: now)
      end

      jwt = Helpers::JwtHelper.issue(user: user, device: device)
      success({ token: jwt }, status: 200)
    rescue Ed25519::VerifyError, ArgumentError
      failure("invalid_signature", status: 401)
    end
  end
end
