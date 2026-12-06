require "base64"
require "ed25519"

module Helpers
  # Verifies the Ed25519 proof attached to a state-changing student request.
  #
  # The signature covers the action, device uid, timestamp, nonce and a digest
  # of the request content. The timestamp limits how long a capture is useful;
  # the single-use nonce stops a capture from being replayed inside that window.
  class RequestSignature
    VERSION = "yaaa-request-v1".freeze
    ACTION_CHECK_IN = "attendance.check_in".freeze
    ACTION_REQUEST_CREATE = "attendance_request.create".freeze

    # TECH DEBT(configs): clock skew and nonce TTL belong in the configs table.
    CLOCK_SKEW = 30
    NONCE_TTL = 60
    MAX_NONCE_LENGTH = 128
    NONCE_PATTERN = /\A[A-Za-z0-9_-]{16,#{MAX_NONCE_LENGTH}}\z/

    Failure = Struct.new(:code, :status)

    class << self
      def verify(device:, action:, timestamp:, nonce:, signature:, content_digest:)
        new(
          device: device,
          action: action,
          timestamp: timestamp,
          nonce: nonce,
          signature: signature,
          content_digest: content_digest
        ).verify
      end

      def payload(device_uid:, action:, timestamp:, nonce:, content_digest:)
        [VERSION, "POST", action, device_uid, timestamp, nonce, content_digest].join("\n")
      end
    end

    def initialize(device:, action:, timestamp:, nonce:, signature:, content_digest:)
      @device = device
      @action = action
      @timestamp = timestamp
      @nonce = nonce
      @signature = signature
      @content_digest = content_digest
    end

    # Returns nil on success, or a Failure with a stable error code and status.
    def verify
      return failure("signature_required", 401) if missing_input?

      issued_at = parse_timestamp
      return failure("invalid_timestamp", 422) unless issued_at
      return failure("stale_timestamp", 401) if (Time.now.to_i - issued_at).abs > CLOCK_SKEW
      return failure("invalid_nonce", 422) unless valid_nonce?
      return failure("invalid_signature", 401) unless valid_signature?
      return failure("request_replayed", 409) unless claim_nonce

      nil
    rescue Ed25519::VerifyError, ArgumentError
      failure("invalid_signature", 401)
    rescue StandardError => e
      raise unless unavailable_error?(e)

      failure("signature_verification_unavailable", 503)
    end

    private

    def missing_input?
      [@timestamp, @nonce, @signature].any? { |value| value.to_s.strip.empty? }
    end

    def parse_timestamp
      Integer(@timestamp.to_s, 10)
    rescue ArgumentError, TypeError
      nil
    end

    def valid_nonce?
      NONCE_PATTERN.match?(@nonce.to_s)
    end

    def valid_signature?
      return false unless @device

      verify_key = Ed25519::VerifyKey.new(Base64.strict_decode64(@device.public_key.to_s))
      signature = Base64.strict_decode64(@signature.to_s)

      verify_key.verify(signature, payload)
      true
    end

    def payload
      self.class.payload(
        device_uid: @device.uid,
        action: @action,
        timestamp: @timestamp,
        nonce: @nonce,
        content_digest: @content_digest
      )
    end

    def claim_nonce
      Helpers::TokenStore.claim_request_nonce(
        @device.uid,
        @nonce,
        ttl: NONCE_TTL
      )
    end

    def failure(code, status)
      Failure.new(code, status)
    end

    def unavailable_error?(error)
      return true if error.is_a?(IOError) || error.is_a?(SystemCallError)
      return true if defined?(Redis::BaseError) && error.is_a?(Redis::BaseError)
      return true if defined?(ConnectionPool::TimeoutError) && error.is_a?(ConnectionPool::TimeoutError)

      false
    end
  end
end
