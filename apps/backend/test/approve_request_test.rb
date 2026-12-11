require_relative 'test_helper'

class ApproveRequestTest < PostgresTest
  NOW = Time.new(2026, 12, 9, 9, 0, 0, '+07:00') # Wednesday

  def setup
    super
    @academic_year = create_academic_year
    @group = create_group(academic_year: @academic_year)
    @room = create_room
    @subject = create_subject
    @user, @teacher = create_teacher_user
    @other_user, = create_teacher_user(name: 'Bu Sari')
    @student = create_student
    create_enrollment(student: @student, group: @group, academic_year: @academic_year)
    @wednesday = create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @teacher,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 7, 0), end_time: Time.new(2000, 1, 1, 7, 40)
    )
    @wednesday_second = create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @teacher,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 8, 0), end_time: Time.new(2000, 1, 1, 8, 40)
    )
    @thursday = create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @teacher,
      day_of_week: 4, start_time: Time.new(2000, 1, 1, 7, 0), end_time: Time.new(2000, 1, 1, 7, 40)
    )
    @request = create_request(
      student: @student, kind: 'excused',
      start_date: Date.new(2026, 12, 9), end_date: Date.new(2026, 12, 10)
    )
  end

  def test_inserts_overwrites_and_keeps_the_planned_lessons
    absent = Attendance.create(
      student_id: @student.id, schedule_id: @wednesday.id,
      attendance_date: Date.new(2026, 12, 9), status: 'absent'
    )
    present = Attendance.create(
      student_id: @student.id, schedule_id: @wednesday_second.id,
      attendance_date: Date.new(2026, 12, 9), status: 'present'
    )

    result = approve

    assert result.success?
    assert_equal 2, result.data[:written]
    assert_equal 1, result.data[:kept]
    assert_equal 'accepted', result.data[:request].request_status
    assert_equal @user.id, result.data[:request].closed_by
    assert_equal NOW, result.data[:request].closed_at

    assert_equal 'excused', Attendance[absent.id].status
    assert_equal @request.id, Attendance[absent.id].request_attendance_id
    assert_equal 'present', Attendance[present.id].status
    assert_nil Attendance[present.id].request_attendance_id
    assert Attendance.active.where(schedule_id: @thursday.id, attendance_date: Date.new(2026, 12, 10)).any?

    correction = AttendanceCorrection.first(attendance_id: absent.id)
    assert_equal 'absent', correction.from_status
    assert_equal 'excused', correction.to_status
    assert_equal @request.id, correction.request_attendance_id
  end

  def test_an_already_processed_request_is_refused
    @request.update(request_status: 'accepted', closed_by: @user.id, closed_at: NOW)

    result = approve

    assert_failure(result, 'request_already_processed', 409)
  end

  def test_an_unrelated_teacher_is_refused
    result = approve(user: @other_user)

    assert_failure(result, 'forbidden', 403)
  end

  def test_an_unknown_request_is_refused
    result = approve(request_id: 999_999)

    assert_failure(result, 'request_not_found', 404)
  end

  private

  def approve(user: @user, request_id: @request.id)
    Attendances::ApproveRequestService.call(user: user, request_id: request_id, now: NOW)
  end

  def assert_failure(result, code, status)
    assert result.failure?, "expected failure #{code}"
    assert_equal [code], result.errors
    assert_equal status, result.status
  end
end
