require_relative "test_helper"
require "rack"
require "stringio"

class AttendanceRequestTest < PostgresTest
  def setup
    super
    @upload_dir = Dir.mktmpdir
    @previous_upload_dir = ENV.fetch("UPLOAD_DIR", nil)
    ENV["UPLOAD_DIR"] = @upload_dir
    @user = create_user
    @student = create_student(user: @user)
  end

  def teardown
    ENV["UPLOAD_DIR"] = @previous_upload_dir
    FileUtils.remove_entry(@upload_dir) if @upload_dir && File.directory?(@upload_dir)
    super
  end

  def params(overrides = {})
    {
      "kind" => "excused",
      "start_date" => "2026-12-05",
      "end_date" => "2026-12-06",
      "reason" => "Sakit demam",
      "file" => nil
    }.merge(overrides)
  end

  def upload(filename: "surat.pdf", type: "application/pdf", body: "proof")
    Rack::Multipart::UploadedFile.new(
      io: StringIO.new(body),
      content_type: type,
      filename: filename
    )
  end

  def create_request(params: self.params, user: @user)
    Attendances::RequestCreateService.call(user: user, params: params)
  end

  def assert_failure(result, code, status)
    assert result.failure?, "expected failure #{code}, got success"
    assert_equal [code], result.errors
    assert_equal status, result.status
  end

  def test_creates_an_on_review_request
    result = create_request

    assert result.success?
    assert_equal 201, result.status
    request = result.data
    persisted = RequestAttendance[request.id]

    refute_nil persisted
    assert_equal @student.id, persisted.student_id
    assert_equal Date.new(2026, 12, 5), persisted.start_date
    assert_equal Date.new(2026, 12, 6), persisted.end_date
    assert_equal "Sakit demam", persisted.request_reason
    assert_equal "on_review", persisted.request_status
    assert_equal "excused", persisted.status
    assert_nil persisted.file_url
  end

  def test_end_date_defaults_to_start_date
    result = create_request(params: params("end_date" => ""))

    assert result.success?
    assert_equal Date.new(2026, 12, 5), result.data.end_date
  end

  def test_rejects_an_end_date_before_the_start
    assert_failure(create_request(params: params("end_date" => "2026-12-04")), "invalid_date_range", 422)
    assert_equal 0, RequestAttendance.count
  end

  def test_rejects_an_unknown_kind
    assert_failure(create_request(params: params("kind" => "holiday")), "invalid_request_kind", 422)
    assert_equal 0, RequestAttendance.count
  end

  def test_rejects_an_invalid_start_date
    assert_failure(create_request(params: params("start_date" => "05-12-2026")), "invalid_start_date", 422)
    assert_equal 0, RequestAttendance.count
  end

  def test_rejects_a_blank_reason
    assert_failure(create_request(params: params("reason" => "   ")), "request_reason_required", 422)
    assert_equal 0, RequestAttendance.count
  end

  def test_rejects_a_reason_over_500_characters
    assert_failure(create_request(params: params("reason" => "a" * 501)), "request_reason_too_long", 422)
    assert_equal 0, RequestAttendance.count
  end

  def test_rejects_a_missing_student_profile
    assert_failure(create_request(user: create_user), "student_profile_not_found", 403)
    assert_equal 0, RequestAttendance.count
  end

  def test_saves_an_uploaded_file
    result = create_request(params: params("file" => upload))

    assert result.success?
    request = RequestAttendance[result.data.id]
    refute_nil request.file_url
    assert request.file_url.end_with?(".pdf")
    path = File.join(@upload_dir, request.file_url)
    assert File.exist?(path)
    assert_equal "proof", File.binread(path)
    assert_equal "application/pdf", Attendances::RequestFileStore.type_for(request.file_url)
  end

  def test_rejects_an_unsupported_file_type
    file = upload(filename: "notes.txt", type: "text/plain")

    assert_failure(create_request(params: params("file" => file)), "file_type_not_allowed", 422)
    assert_equal 0, RequestAttendance.count
    assert_empty Dir.children(@upload_dir)
  end

  def test_rejects_a_file_over_five_megabytes
    body = "a" * (Attendances::RequestFileStore::MAX_BYTES + 1)
    file = upload(body: body)

    assert_failure(create_request(params: params("file" => file)), "file_too_large", 422)
    assert_equal 0, RequestAttendance.count
    assert_empty Dir.children(@upload_dir)
  end

  def test_lists_only_the_students_own_requests
    own_older = create_request_row(created_at: Time.new(2026, 12, 5, 8, 0, 0, "+07:00"))
    own_newer = create_request_row(created_at: Time.new(2026, 12, 5, 9, 0, 0, "+07:00"))
    other_user = create_user
    other_student = create_student(user: other_user)
    create_request_row(student: other_student, created_at: Time.new(2026, 12, 5, 10, 0, 0, "+07:00"))

    result = Attendances::RequestListService.call(user: @user)

    assert result.success?
    assert_equal [own_newer.id, own_older.id], result.data.map(&:id)
  end

  def test_list_rejects_a_missing_student_profile
    result = Attendances::RequestListService.call(user: create_user)

    assert_failure(result, "student_profile_not_found", 403)
  end

  def test_serializer_shape
    closer = create_user(name: "Budi Santoso")
    request = create_request_row(
      end_date: Date.new(2026, 12, 6),
      file_url: "abc.PDF",
      status: "on_review",
      kind: "sick",
      created_at: Time.new(2026, 12, 5, 8, 0, 0, "+07:00"),
      closed_by: closer.id
    )

    hash = AttendanceRequestSerializer.render_as_hash(request)

    assert_equal request.id, hash[:id]
    assert_equal "sick", hash[:kind]
    assert_equal "2026-12-05", hash[:start_date]
    assert_equal "2026-12-06", hash[:end_date]
    assert_equal 2, hash[:days]
    assert_equal "Sakit demam", hash[:reason]
    assert_equal "on_review", hash[:status]
    assert_equal true, hash[:has_file]
    assert_equal "application/pdf", hash[:file_type]
    assert_equal "2026-12-05T08:00:00+07:00", hash[:created_at]
    assert_equal "Budi Santoso", hash[:closed_by]
    assert_nil hash[:student]
    assert_nil hash[:study_group]
  end

  def test_serializer_handles_a_missing_file
    request = create_request_row(file_url: nil, end_date: nil)

    hash = AttendanceRequestSerializer.render_as_hash(request)

    assert_equal "2026-12-05", hash[:end_date]
    assert_equal 1, hash[:days]
    assert_equal false, hash[:has_file]
    assert_nil hash[:file_type]
    assert_nil hash[:closed_by]
  end

  private

  def create_request_row(student: @student, end_date: Date.new(2026, 12, 6), file_url: nil,
                         status: "on_review", kind: "excused", created_at: Time.new(2026, 12, 5, 8, 0, 0, "+07:00"),
                         closed_by: nil)
    RequestAttendance.create(
      student_id: student.id,
      start_date: Date.new(2026, 12, 5),
      end_date: end_date,
      request_reason: "Sakit demam",
      file_url: file_url,
      request_status: status,
      status: kind,
      created_at: created_at,
      closed_at: closed_by ? Time.new(2026, 12, 5, 10, 0, 0, "+07:00") : nil,
      closed_by: closed_by
    )
  end
end

class RequestFileStoreTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @store = Attendances::RequestFileStore.new(dir: @dir)
  end

  def teardown
    FileUtils.remove_entry(@dir) if @dir && File.directory?(@dir)
  end

  def upload(filename:, type:, body: "proof")
    Rack::Multipart::UploadedFile.new(
      io: StringIO.new(body),
      content_type: type,
      filename: filename
    )
  end

  def test_saves_a_pdf_with_a_random_basename
    basename = @store.save(upload(filename: "surat.pdf", type: "application/pdf", body: "hello"))

    assert basename.end_with?(".pdf")
    assert_equal "hello", File.binread(File.join(@dir, basename))
    assert_equal "application/pdf", Attendances::RequestFileStore.type_for(basename)
  end

  def test_accepts_jpg_and_png
    assert @store.save(upload(filename: "a.jpg", type: "image/jpeg")).end_with?(".jpg")
    assert @store.save(upload(filename: "b.png", type: "image/png")).end_with?(".png")
  end

  def test_rejects_an_unsupported_extension
    error = assert_raises(Attendances::RequestFileStore::InvalidFile) do
      @store.save(upload(filename: "notes.txt", type: "text/plain"))
    end

    assert_equal "file_type_not_allowed", error.code
  end

  def test_rejects_a_mismatched_content_type
    error = assert_raises(Attendances::RequestFileStore::InvalidFile) do
      @store.save(upload(filename: "surat.pdf", type: "image/png"))
    end

    assert_equal "file_type_not_allowed", error.code
  end

  def test_rejects_a_file_over_five_megabytes
    body = "a" * (Attendances::RequestFileStore::MAX_BYTES + 1)
    error = assert_raises(Attendances::RequestFileStore::InvalidFile) do
      @store.save(upload(filename: "surat.pdf", type: "application/pdf", body: body))
    end

    assert_equal "file_too_large", error.code
  end

  def test_no_file_is_allowed
    assert_nil @store.save(nil)
    assert_nil @store.save("")
    assert_nil @store.save({})
  end

  def test_delete_removes_only_the_basename
    basename = @store.save(upload(filename: "surat.pdf", type: "application/pdf"))
    @store.delete(basename)

    refute File.exist?(File.join(@dir, basename))
  end
end
