require "jwt"

module Helpers
  # Stateless JWT encoding and decoding for device-bound sessions.
  module JwtHelper
    ALGO = "HS256"
    TTL  = 90 * 86_400 # 90 days

    module_function

    def issue(user:, device:)
      now = Time.now.to_i
      JWT.encode({ sub: user.id, dev: device.id, iat: now, exp: now + TTL }, secret, ALGO)
    end

    def decode(token)
      return nil if token.to_s.empty?

      payload, = JWT.decode(token, secret, true, { algorithm: ALGO })
      payload
    rescue JWT::DecodeError
      nil
    end

    def authenticate(token)
      claims = decode(token)
      return nil unless claims

      device = Device.active.where(id: claims["dev"], user_id: claims["sub"]).first
      return nil unless device

      user = User.active.where(id: claims["sub"]).first
      return nil unless user

      { user: user, device: device }
    end

    def secret
      @secret ||= ENV.fetch("JWT_SECRET")
    end
  end
end
