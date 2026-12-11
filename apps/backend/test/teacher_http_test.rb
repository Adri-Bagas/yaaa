require_relative 'test_helper'
require 'rack/mock'
require 'json'

require_relative '../app'

class TeacherHttpTest < PostgresTest
  APP = Middleware::Authenticate.new(App.app)
  DATE = Date.new(2026, 12, 9) # Wednesday

  def setup
    super
    @upload_dir = Dir.mktmpdir
    @previous_upload_dir = ENV.fetch('UPLOAD_DIR', nil)
    ENV['UPLOAD_DIR'] = @upload_dir

    @academic_year = create_academic_year
    @group = create_group(academic_year: @academic_year, name: '7A')
    @room = create_room
    @subject = create_subject(name: 'Matematika')
    @teacher_user, @teacher = create_teacher_user
    @student = create_student(name: 'Siti Aminah')
    create_enrollment(student: @student, group: @group, academic_year: @academic_year)
    @schedule = create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @teacher,
      day_of_week: DATE.wday, start_time: Time.new(2000, 1, 1, 7, 0), end_time: Time.new(2000, 1, 1, 7, 40)
    )
    @teacher_jwt = jwt_for(@teacher_user)
    @student_jwt = jwt_for(@student.user)
    @request = create_request(student: @student, start_date: DATE, end_date: DATE)
  end

  def teardown
    ENV['UPLOAD_DIR'] = @previous_upload_dir
    FileUtils.remove_entry(@upload_dir) if @upload_dir && File.directory?(@upload_dir)
    super
  end

  def test_today_requires_a_token
    response = request.get('/api/teacher/today')

    assert_equal 401, response.status
  end

  def test_today_returns_the_lesson_shape
    response = get("/api/teacher/today?date=#{DATE.iso8601}")

    assert_equal 200, response.status
    payload = JSON.parse(response.body)
    assert_equal DATE.iso8601, payload['date']
    assert_equal 1, payload['lessons'].length
    lesson = payload['lessons'].first
    assert_equal @schedule.id, lesson['id']
    assert_equal 'Matematika', lesson['subject']
    assert_equal '7A', lesson['study_group']
    assert_equal 3, lesson['day_of_week']
    assert_equal '07:00', lesson['start_time']
    assert_equal 1, lesson['period']
    assert_equal 'over', lesson['window']
    assert_equal 1, lesson['counts']['total']
    assert_equal 1, lesson['counts']['none']
  end

  def test_today_is_forbidden_to_a_student
    response = get('/api/teacher/today', jwt: @student_jwt)

    assert_equal 403, response.status
  end

  def test_today_rejects_a_future_date
    response = get("/api/teacher/today?date=#{(Date.today + 5).iso8601}")

    assert_equal 422, response.status
    assert_equal ['future_date'], JSON.parse(response.body)['errors']
  end

  def test_roster_returns_students_and_a_null_attendance
    response = get("/api/teacher/schedules/#{@schedule.id}/roster?date=#{DATE.iso8601}")

    assert_equal 200, response.status
    payload = JSON.parse(response.body)
    assert_equal @schedule.id, payload['lesson']['id']
    assert_equal 1, payload['students'].length
    assert_equal 'Siti Aminah', payload['students'].first['name']
    assert_nil payload['students'].first['attendance']
    assert_equal [], payload['students'].first['corrections']
  end

  def test_roster_rejects_an_unknown_schedule
    response = get("/api/teacher/schedules/999999/roster?date=#{DATE.iso8601}")

    assert_equal 404, response.status
  end

  def test_a_correction_writes_the_attendance_and_the_trail
    response = put_json('/api/teacher/attendances', {
      schedule_id: @schedule.id,
      student_id: @student.id,
      date: DATE.iso8601,
      status: 'sick',
      reason: 'Surat dokter'
    })

    assert_equal 200, response.status
    payload = JSON.parse(response.body)
    assert_equal 'sick', payload['attendance']['status']
    assert_equal 'sick', payload['correction']['to_status']
    assert_nil payload['correction']['from_status']
  end

  def test_a_correction_requires_a_reason
    response = put_json('/api/teacher/attendances', {
      schedule_id: @schedule.id,
      student_id: @student.id,
      date: DATE.iso8601,
      status: 'sick',
      reason: ''
    })

    assert_equal 422, response.status
    assert_equal ['reason_required'], JSON.parse(response.body)['errors']
  end

  def test_requests_list_is_scoped_and_carries_the_student
    response = get('/api/teacher/requests')

    assert_equal 200, response.status
    payload = JSON.parse(response.body)
    assert_equal 1, payload.length
    assert_equal @request.id, payload.first['id']
    assert_equal 'excused', payload.first['kind']
    assert_equal 'on_review', payload.first['status']
    assert_equal 'Siti Aminah', payload.first['student']['name']
    assert_equal '7A', payload.first['study_group']
  end

  def test_request_detail_and_proof_stream
    File.binwrite(File.join(@upload_dir, 'proof.pdf'), '%PDF-1.4')
    @request.update(file_url: 'proof.pdf')

    detail = get("/api/teacher/requests/#{@request.id}")
    assert_equal 200, detail.status
    assert_equal true, JSON.parse(detail.body)['has_file']

    proof = get("/api/teacher/requests/#{@request.id}/file")

    assert_equal 200, proof.status
    assert_equal 'application/pdf', proof.headers['content-type']
    assert_equal 'private, no-store', proof.headers['cache-control']
    assert_equal 'nosniff', proof.headers['x-content-type-options']
    assert_includes proof.headers['content-disposition'], 'bukti-'
    assert_equal '%PDF-1.4', proof.body
  end

  def test_request_proof_is_missing_when_the_file_is_gone
    @request.update(file_url: 'missing.pdf')

    response = get("/api/teacher/requests/#{@request.id}/file")

    assert_equal 404, response.status
    assert_equal 'file_not_found', JSON.parse(response.body)['error']
  end

  def test_approving_a_request_reports_written_and_kept
    response = post_json("/api/teacher/requests/#{@request.id}/approve")

    assert_equal 200, response.status
    payload = JSON.parse(response.body)
    assert_equal 'accepted', payload['status']
    assert_equal 1, payload['written']
    assert_equal 0, payload['kept']
  end

  def test_approving_again_is_a_conflict
    post_json("/api/teacher/requests/#{@request.id}/approve")

    response = post_json("/api/teacher/requests/#{@request.id}/approve")

    assert_equal 409, response.status
    assert_equal ['request_already_processed'], JSON.parse(response.body)['errors']
  end

  def test_rejecting_a_request_requires_a_reason
    response = post_json("/api/teacher/requests/#{@request.id}/reject", { reason: ' ' })

    assert_equal 422, response.status
  end

  def test_rejecting_a_request_closes_it
    response = post_json("/api/teacher/requests/#{@request.id}/reject", { reason: 'Surat kurang jelas' })

    assert_equal 200, response.status
    payload = JSON.parse(response.body)
    assert_equal 'rejected', payload['status']
    assert_equal 'Surat kurang jelas', payload['reject_reason']
  end

  private

  def jwt_for(user)
    keys = create_device(user: user)
    Helpers::JwtHelper.issue(user: user, device: keys.device)
  end

  def get(path, jwt: @teacher_jwt)
    request.get(path, 'HTTP_AUTHORIZATION' => "Bearer #{jwt}")
  end

  def put_json(path, body, jwt: @teacher_jwt)
    request.put(
      path,
      input: JSON.generate(body),
      'CONTENT_TYPE' => 'application/json',
      'HTTP_AUTHORIZATION' => "Bearer #{jwt}"
    )
  end

  def post_json(path, body = {}, jwt: @teacher_jwt)
    request.post(
      path,
      input: JSON.generate(body),
      'CONTENT_TYPE' => 'application/json',
      'HTTP_AUTHORIZATION' => "Bearer #{jwt}"
    )
  end

  def request
    Rack::MockRequest.new(APP)
  end
end
