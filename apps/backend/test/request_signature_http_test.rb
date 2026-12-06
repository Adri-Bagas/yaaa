require_relative "test_helper"
require "rack/mock"
require "rack/multipart"
require "stringio"
require "roda"

require_relative "../app/controllers/controller"
Dir[File.expand_path("../app/controllers/*.rb", __dir__)].sort.each do |file|
  require file unless file.end_with?("/controller.rb")
end
Dir[File.expand_path("../routes/*.rb", __dir__)].sort.each { |file| require file }
require_relative "../app"

class RequestSignatureHttpTest < PostgresTest
  APP = Middleware::Authenticate.new(App.app)

  def setup
    super
    @upload_dir = Dir.mktmpdir
    @previous_upload_dir = ENV.fetch("UPLOAD_DIR", nil)
    ENV["UPLOAD_DIR"] = @upload_dir

    @user = create_user
    assign_role(@user, "student")
    @student = create_student(user: @user)
    @keys = create_device(user: @user)
    @jwt = Helpers::JwtHelper.issue(user: @user, device: @keys.device)
  end

  def teardown
    ENV["UPLOAD_DIR"] = @previous_upload_dir
    FileUtils.remove_entry(@upload_dir) if @upload_dir && File.directory?(@upload_dir)
    super
  end

  def post(path, body:, content_type: "application/json", headers: {})
    Rack::MockRequest.new(APP).post(
      path,
      {
        :input => body,
        "CONTENT_TYPE" => content_type,
        "HTTP_AUTHORIZATION" => "Bearer #{@jwt}"
      }.merge(headers)
    )
  end

  def signed_headers(action:, content_digest:, timestamp: Time.now.to_i,
                     nonce: SecureRandom.urlsafe_base64(24))
    signed = sign_request(
      @keys,
      action: action,
      content_digest: content_digest,
      timestamp: timestamp,
      nonce: nonce
    )

    {
      "HTTP_X_DEVICE_TIMESTAMP" => signed[:timestamp].to_s,
      "HTTP_X_DEVICE_NONCE" => signed[:nonce],
      "HTTP_X_DEVICE_SIGNATURE" => signed[:signature]
    }
  end

  def test_check_in_requires_signed_headers
    response = post("/api/attendances", body: JSON.generate(schedule_id: 999_999))

    assert_equal 401, response.status
    assert_equal "signature_required", JSON.parse(response.body)["error"]
  end

  def test_check_in_accepts_a_valid_signature
    body = JSON.generate(schedule_id: 999_999)
    headers = signed_headers(
      action: Helpers::RequestSignature::ACTION_CHECK_IN,
      content_digest: Digest::SHA256.hexdigest(body)
    )

    response = post("/api/attendances", body: body, headers: headers)

    assert_equal 404, response.status
    assert_equal ["schedule_not_found"], JSON.parse(response.body)["errors"]
  end

  def test_check_in_rejects_a_changed_body
    body = JSON.generate(schedule_id: 999_999)
    headers = signed_headers(
      action: Helpers::RequestSignature::ACTION_CHECK_IN,
      content_digest: Digest::SHA256.hexdigest(body)
    )

    response = post(
      "/api/attendances",
      body: JSON.generate(schedule_id: 999_998),
      headers: headers
    )

    assert_equal 401, response.status
    assert_equal "invalid_signature", JSON.parse(response.body)["error"]
  end

  def test_check_in_rejects_a_replayed_failed_request
    body = JSON.generate(schedule_id: 999_999)
    nonce = SecureRandom.urlsafe_base64(24)
    headers = signed_headers(
      action: Helpers::RequestSignature::ACTION_CHECK_IN,
      content_digest: Digest::SHA256.hexdigest(body),
      nonce: nonce
    )

    first = post("/api/attendances", body: body, headers: headers)
    second = post("/api/attendances", body: body, headers: headers)

    assert_equal 404, first.status
    assert_equal 409, second.status
    assert_equal "request_replayed", JSON.parse(second.body)["error"]
  end

  def test_attendance_request_accepts_a_signed_multipart_body
    params = {
      "kind" => "excused",
      "start_date" => "2026-12-05",
      "end_date" => "2026-12-06",
      "reason" => "Sakit demam",
      "file" => Rack::Multipart::UploadedFile.new(
        io: StringIO.new("proof"),
        content_type: "application/pdf",
        filename: "surat.pdf"
      )
    }
    digest = Attendances::RequestSignature.digest(params)
    headers = signed_headers(
      action: Helpers::RequestSignature::ACTION_REQUEST_CREATE,
      content_digest: digest
    )

    response = post(
      "/api/attendance-requests",
      body: Rack::Multipart.build_multipart(params),
      content_type: "multipart/form-data; boundary=#{Rack::Multipart::MULTIPART_BOUNDARY}",
      headers: headers
    )

    assert_equal 201, response.status
    payload = JSON.parse(response.body)
    assert_equal "excused", payload["kind"]
    assert_equal true, payload["has_file"]
    assert_equal "application/pdf", payload["file_type"]
  end

  def test_attendance_request_rejects_a_changed_file
    params = {
      "kind" => "excused",
      "start_date" => "2026-12-05",
      "end_date" => "2026-12-06",
      "reason" => "Sakit demam",
      "file" => Rack::Multipart::UploadedFile.new(
        io: StringIO.new("proof"),
        content_type: "application/pdf",
        filename: "surat.pdf"
      )
    }
    headers = signed_headers(
      action: Helpers::RequestSignature::ACTION_REQUEST_CREATE,
      content_digest: Attendances::RequestSignature.digest(params)
    )
    params["file"] = Rack::Multipart::UploadedFile.new(
      io: StringIO.new("different proof"),
      content_type: "application/pdf",
      filename: "surat.pdf"
    )

    response = post(
      "/api/attendance-requests",
      body: Rack::Multipart.build_multipart(params),
      content_type: "multipart/form-data; boundary=#{Rack::Multipart::MULTIPART_BOUNDARY}",
      headers: headers
    )

    assert_equal 401, response.status
    assert_equal "invalid_signature", JSON.parse(response.body)["error"]
  end
end
