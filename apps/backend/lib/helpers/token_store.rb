require "securerandom"

module Helpers
  # Short-lived Redis tokens for enrollment, login challenges and request nonces.
  module TokenStore
    ENROLL_TTL    = 300
    CHALLENGE_TTL = 60

    module_function

    def issue_enrollment(user_id)
      token = SecureRandom.urlsafe_base64(32)
      REDIS.with { |r| r.setex("enroll_token:#{token}", ENROLL_TTL, user_id.to_s) }
      token
    end

    def consume_enrollment(token)
      return nil if token.to_s.empty?

      REDIS.with { |r| r.getdel("enroll_token:#{token}") }
    end

    def store_challenge(device_uid, user_id)
      nonce = SecureRandom.base64(32)
      REDIS.with { |r| r.setex("login_challenge:#{device_uid}", CHALLENGE_TTL, "#{user_id}:#{nonce}") }
      nonce
    end

    def consume_challenge(device_uid)
      raw = REDIS.with { |r| r.getdel("login_challenge:#{device_uid}") }
      raw&.split(":", 2)
    end

    # Atomically claims a client nonce. Returns true for the first use and
    # false when the same nonce was already used.
    def claim_request_nonce(device_uid, nonce, ttl:)
      key = "request_nonce:#{device_uid}:#{nonce}"
      REDIS.with { |r| r.set(key, "1", nx: true, ex: Integer(ttl)) }
    end
  end
end
