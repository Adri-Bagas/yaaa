require_relative 'test_helper'
require 'rack/mock'
require 'json'

require_relative '../app'

class HomeroomHttpTest < PostgresTest
  APP = Middleware::Authenticate.new(App.app)
  DATE = Date.new(2026, 12, 9) # Wednesday

  def setup
    super
    @academic_year = create_academic_year(year: '2026/2027')
    @group = create_group(academic_year: @academic_year, name: '7A')
    @room = create_room
    @subject = create_subject(name: 'Matematika')
    @wali_user, @wali = create_teacher_user(name: 'Pak Wali')
    @plain_user, = create_teacher_user(name: 'Pak Biasa')
    @group.update(homeroom_teacher_id: @wali.id)
    @student = create_student(name: 'Siti Aminah')
    create_enrollment(student: @student, group: @group, academic_year: @academic_year)
    @schedule = create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @wali,
      day_of_week: DATE.wday, start_time: Time.new(2000, 1, 1, 7, 0), end_time: Time.new(2000, 1, 1, 7, 40)
    )
    Attendance.create(
      student_id: @student.id, schedule_id: @schedule.id,
      attendance_date: DATE, status: 'present'
    )
    @wali_jwt = jwt_for(@wali_user)
    @plain_jwt = jwt_for(@plain_user)
  end

  def test_groups_returns_the_callers_homeroom_groups
    response = get('/api/homeroom/groups')

    assert_equal 200, response.status
    payload = JSON.parse(response.body)
    assert_equal 1, payload.length
    assert_equal '7A', payload.first['name']
    assert_equal '2026/2027', payload.first['academic_year']
    assert_equal 1, payload.first['students']
  end

  def test_groups_is_forbidden_without_a_homeroom_group
    response = get('/api/homeroom/groups', jwt: @plain_jwt)

    assert_equal 403, response.status
  end

  def test_recap_returns_the_frontend_shape
    response = get("/api/homeroom/groups/#{@group.id}/recap?from=#{DATE.iso8601}&to=#{DATE.iso8601}")

    assert_equal 200, response.status
    payload = JSON.parse(response.body)
    assert_equal({ 'id' => @group.id, 'name' => '7A' }, payload['group'])
    assert_equal DATE.iso8601, payload['from']
    assert_equal 75, payload['threshold']
    assert_equal 100, payload['students'].first['tally']['percent']
    assert_equal 'Matematika', payload['subjects'].first['name']
    assert_equal DATE.iso8601, payload['dates'].first['date']
  end

  def test_recap_rejects_a_backwards_range
    response = get("/api/homeroom/groups/#{@group.id}/recap?from=2026-12-10&to=2026-12-09")

    assert_equal 422, response.status
    assert_equal ['invalid_date_range'], JSON.parse(response.body)['errors']
  end

  def test_recap_csv_is_a_download_with_a_bom
    response = get("/api/homeroom/groups/#{@group.id}/recap.csv?from=#{DATE.iso8601}&to=#{DATE.iso8601}")

    assert_equal 200, response.status
    assert_includes response.headers['content-type'], 'text/csv'
    assert_includes response.headers['content-disposition'], 'attachment'
    assert_includes response.headers['content-disposition'], "rekap-7A-#{DATE.iso8601}-#{DATE.iso8601}.csv"
    assert response.body.start_with?("\uFEFF")
    assert_includes response.body, 'NIS,Nama,Pertemuan,Hadir'
    assert_includes response.body, 'Siti Aminah'
  end

  def test_day_returns_lessons_and_statuses
    response = get("/api/homeroom/groups/#{@group.id}/days/#{DATE.iso8601}")

    assert_equal 200, response.status
    payload = JSON.parse(response.body)
    assert_equal DATE.iso8601, payload['date']
    assert_equal 1, payload['lessons'].length
    assert_equal 1, payload['lessons'].first['period']
    assert_equal 'present', payload['students'].first['statuses'][@schedule.id.to_s]
  end

  def test_day_rejects_an_invalid_date
    response = get("/api/homeroom/groups/#{@group.id}/days/bukan-tanggal")

    assert_equal 422, response.status
    assert_equal ['invalid_date'], JSON.parse(response.body)['errors']
  end

  private

  def jwt_for(user)
    keys = create_device(user: user)
    Helpers::JwtHelper.issue(user: user, device: keys.device)
  end

  def get(path, jwt: @wali_jwt)
    Rack::MockRequest.new(APP).get(path, 'HTTP_AUTHORIZATION' => "Bearer #{jwt}")
  end
end
