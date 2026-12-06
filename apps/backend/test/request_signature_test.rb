require_relative "test_helper"

class RequestSignatureTest < PostgresTest
  ACTION = Helpers::RequestSignature::ACTION_CHECK_IN
  DIGEST = Digest::SHA256.hexdigest('{"schedule_id":1}')

  def setup
    super
    @user = create_user
    @keys = create_device(user: @user)
    @timestamp = Time.now.to_i
  end

  def signed(overrides = {})
    timestamp = overrides.fetch(:timestamp, @timestamp)
    nonce = overrides.fetch(:nonce, SecureRandom.urlsafe_base64(24))
    action = overrides.fetch(:action, ACTION)
    digest = overrides.fetch(:content_digest, DIGEST)
    signature = overrides.fetch(:signature) do
      sign_request(
        @keys,
        action: action,
        content_digest: digest,
        timestamp: timestamp,
        nonce: nonce
      )[:signature]
    end

    {
      device: @keys.device,
      action: action,
      timestamp: timestamp,
      nonce: nonce,
      signature: signature,
      content_digest: digest
    }
  end

  def assert_failure(failure, code, status)
    refute_nil failure
    assert_equal code, failure.code
    assert_equal status, failure.status
  end

  def test_accepts_a_valid_signature
    assert_nil Helpers::RequestSignature.verify(**signed)
  end

  def test_requires_the_signed_headers
    assert_failure(
      Helpers::RequestSignature.verify(**signed(signature: "")),
      "signature_required",
      401
    )
    assert_failure(
      Helpers::RequestSignature.verify(**signed(timestamp: "")),
      "signature_required",
      401
    )
    assert_failure(
      Helpers::RequestSignature.verify(**signed(nonce: "")),
      "signature_required",
      401
    )
  end

  def test_rejects_a_malformed_timestamp
    assert_failure(
      Helpers::RequestSignature.verify(**signed(timestamp: "not-a-number")),
      "invalid_timestamp",
      422
    )
  end

  def test_rejects_a_stale_timestamp
    stale = @timestamp - Helpers::RequestSignature::CLOCK_SKEW - 1

    assert_failure(
      Helpers::RequestSignature.verify(**signed(timestamp: stale)),
      "stale_timestamp",
      401
    )
  end

  def test_rejects_a_malformed_nonce
    assert_failure(
      Helpers::RequestSignature.verify(**signed(nonce: "short")),
      "invalid_nonce",
      422
    )
  end

  def test_rejects_a_changed_content_digest
    signed_payload = signed
    signed_payload[:content_digest] = Digest::SHA256.hexdigest("other")

    assert_failure(
      Helpers::RequestSignature.verify(**signed_payload),
      "invalid_signature",
      401
    )
  end

  def test_rejects_a_signature_for_another_action
    signed_payload = signed
    signed_payload[:action] = Helpers::RequestSignature::ACTION_REQUEST_CREATE

    assert_failure(
      Helpers::RequestSignature.verify(**signed_payload),
      "invalid_signature",
      401
    )
  end

  def test_rejects_a_signature_from_another_device
    other = create_device(user: create_user)
    signed_payload = signed
    signed_payload[:device] = other.device

    assert_failure(
      Helpers::RequestSignature.verify(**signed_payload),
      "invalid_signature",
      401
    )
  end

  def test_rejects_a_replayed_nonce
    nonce = SecureRandom.urlsafe_base64(24)

    assert_nil Helpers::RequestSignature.verify(**signed(nonce: nonce))

    assert_failure(
      Helpers::RequestSignature.verify(**signed(nonce: nonce)),
      "request_replayed",
      409
    )
  end
end
