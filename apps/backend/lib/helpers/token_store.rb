require "securerandom" 

module Helpers
  class TokenStore
    ENROLL_TTL    = 300
    CHALLENGE_TTL = 60

    class << self
      def issue_enrollment(user_id)        = new.issue_enrollment(user_id)
      def consume_enrollment(token)        = new.consume_enrollment(token)
      def store_challenge(uid, user_id)    = new.store_challenge(uid, user_id)
      def consume_challenge(uid)           = new.consume_challenge(uid)
    end

    def initialize(pool = REDIS)
      @pool = pool
    end

    def issue_enrollment(user_id)
      token = SecureRandom.urlsafe_base64(32)
      @pool.with { |r| r.setex("enroll_token:#{token}", ENROLL_TTL, user_id.to_s) }
      token
    end

    def consume_enrollment(token)
      return nil if token.to_s.empty?
      @pool.with { |r| r.getdel("enroll_token:#{token}") }
    end

    def store_challenge(device_uid, user_id)
      nonce = SecureRandom.base64(32)
      @pool.with { |r| r.setex("login_challenge:#{device_uid}", CHALLENGE_TTL, "#{user_id}:#{nonce}") }
      nonce
    end

    def consume_challenge(device_uid)
      raw = @pool.with { |r| r.getdel("login_challenge:#{device_uid}") }
      raw&.split(":", 2)
    end
  end
end