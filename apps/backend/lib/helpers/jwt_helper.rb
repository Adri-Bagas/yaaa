require "jwt"

module Helpers
  class JwtHelper
    ALGO = "HS256"
    TTL  = 90 * 86_400 # 90 days

    class << self
      def issue(user:, device:) = new.issue(user: user, device: device)
      def decode(token)         = new.decode(token)
      def authenticate(token)   = new.authenticate(token)
    end

    def initialize(secret = ENV.fetch("JWT_SECRET"))
      @secret = secret
    end

    def issue(user:, device:)
      now = Time.now.to_i
      JWT.encode({ sub: user.id, dev: device.id, iat: now, exp: now + TTL }, @secret, ALGO)
    end

    def decode(token)
      return nil if token.to_s.empty?

      payload, = JWT.decode(token, @secret, true, { algorithm: ALGO })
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
  end
end
