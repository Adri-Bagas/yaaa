require_relative 'test_helper'

class CheckInServiceTest < PostgresTest
  ROOM_LATITUDE = -6.1754
  ROOM_LONGITUDE = 106.8272
  NOW = Time.new(2026, 12, 5, 7, 55, 0, '+07:00') # Saturday

  def setup
    super
    @academic_year = create_academic_year
    @group = create_group(academic_year: @academic_year)
    @room = create_room(location: true)
    @subject = create_subject
    @teacher = create_teacher
    @user = create_user
    @student = create_student(user: @user)
    create_enrollment(student: @student, group: @group, academic_year: @academic_year)
    @schedule = create_schedule(
      group: @group,
      room: @room,
      subject: @subject,
      teacher: @teacher,
      day_of_week: NOW.to_date.cwday,
      start_time: Time.new(2000, 1, 1, 8, 0),
      end_time: Time.new(2000, 1, 1, 9, 0)
    )
  end

  def check_in(schedule_id: @schedule.id, now: NOW, user: @user,
               latitude: ROOM_LATITUDE, longitude: ROOM_LONGITUDE, accuracy: 10.0)
    Attendances::CheckInService.call(
      user: user,
      schedule_id: schedule_id,
      latitude: latitude,
      longitude: longitude,
      accuracy: accuracy,
      now: now
    )
  end

  def assert_failure(result, code, status)
    assert result.failure?, "expected failure #{code}, got success"
    assert_equal [code], result.errors
    assert_equal status, result.status
  end

  def test_present_check_in_before_start
    result = with_room_geo(:inside) { check_in }

    assert result.success?
    assert_equal 201, result.status
    attendance = result.data
    assert_equal 'present', attendance.status
    assert_equal NOW.to_date, attendance.attendance_date
    assert_equal NOW.to_i, attendance.check_in_time.to_i
    assert_equal @schedule.id, attendance.schedule_id
    refute_nil attendance.check_in_loc
    assert_equal @schedule.id, attendance.schedule.id
  end

  def test_late_check_in_after_start
    result = with_room_geo(:inside) do
      check_in(now: Time.new(2026, 12, 5, 8, 5, 0, '+07:00'))
    end

    assert result.success?
    assert_equal 'late', result.data.status
  end

  def test_closed_window_is_refused
    result = check_in(now: Time.new(2026, 12, 5, 8, 30, 0, '+07:00'))

    assert_failure(result, 'attendance_window_closed', 422)
  end

  def test_a_lesson_on_another_day_is_refused
    @schedule.update(day_of_week: ((NOW.to_date.cwday % 7) + 1))

    assert_failure(check_in, 'attendance_not_today', 422)
  end

  def test_a_lesson_from_another_group_is_refused
    other_group = create_group(academic_year: @academic_year)
    @schedule.update(study_group_id: other_group.id)

    assert_failure(check_in, 'not_enrolled', 403)
  end

  def test_an_existing_attendance_is_refused
    Attendance.create(
      student_id: @student.id,
      schedule_id: @schedule.id,
      attendance_date: NOW.to_date,
      check_in_time: NOW,
      status: 'present'
    )

    assert_failure(check_in, 'attendance_already_recorded', 409)
  end

  def test_a_missing_student_profile_is_refused
    result = check_in(user: create_user)

    assert_failure(result, 'student_profile_not_found', 403)
  end

  def test_a_missing_schedule_is_refused
    assert_failure(check_in(schedule_id: 999_999), 'schedule_not_found', 404)
  end

  def test_a_room_without_a_point_skips_location
    @room.update(location: nil)

    result = check_in(latitude: nil, longitude: nil, accuracy: nil)

    assert result.success?
    assert_nil result.data.check_in_loc
  end

  def test_a_room_with_a_point_requires_coordinates
    assert_failure(
      check_in(latitude: nil, longitude: nil, accuracy: nil),
      'location_required',
      422
    )
  end

  def test_an_inaccurate_fix_is_refused
    result = with_room_geo(:inaccurate) { check_in }

    assert_failure(result, 'location_inaccurate', 422)
  end

  def test_an_outside_fix_is_refused
    result = with_room_geo(:outside) { check_in }

    assert_failure(result, 'location_outside_radius', 422)
  end

  def test_a_stale_cache_without_a_point_falls_back_to_haversine
    result = with_room_geo(:no_location) { check_in }

    assert result.success?
    refute_nil result.data.check_in_loc
  end

  def test_redis_unavailable_falls_back_to_haversine
    result = with_room_geo(:unavailable) { check_in }

    assert result.success?
    refute_nil result.data.check_in_loc
  end

  def test_redis_unavailable_still_rejects_an_outside_fix
    result = with_room_geo(:unavailable) do
      check_in(latitude: ROOM_LATITUDE + 0.001)
    end

    assert_failure(result, 'location_outside_radius', 422)
  end
end
