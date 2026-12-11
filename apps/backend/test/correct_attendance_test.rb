require_relative 'test_helper'

class CorrectAttendanceTest < PostgresTest
  NOW = Time.new(2026, 12, 9, 7, 30, 0, '+07:00') # Wednesday

  def setup
    super
    @academic_year = create_academic_year
    @group = create_group(academic_year: @academic_year)
    @room = create_room
    @subject = create_subject
    @user, @teacher = create_teacher_user
    @other_user, = create_teacher_user(name: 'Bu Sari')
    @student = create_student
    @outsider = create_student(name: 'Bukan Siswa')
    create_enrollment(student: @student, group: @group, academic_year: @academic_year)
    @schedule = create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @teacher,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 7, 0), end_time: Time.new(2000, 1, 1, 7, 40)
    )
  end

  def test_inserts_a_missing_row_and_logs_the_correction
    result = correct(status: 'sick', reason: 'Surat dokter')

    assert result.success?
    attendance = result.data[:attendance]
    correction = result.data[:correction]
    assert_equal 'sick', attendance.status
    assert_equal 'Surat dokter', attendance.status_notes
    assert_equal @student.id, attendance.student_id
    assert_nil correction.from_status
    assert_equal 'sick', correction.to_status
    assert_equal @user.id, correction.corrected_by
  end

  def test_updates_an_existing_row_and_appends_a_correction
    attendance = Attendance.create(
      student_id: @student.id, schedule_id: @schedule.id,
      attendance_date: NOW.to_date, status: 'absent'
    )

    result = correct(status: 'excused', reason: 'Izin keluarga')

    assert result.success?
    assert_equal 'excused', Attendance[attendance.id].status
    assert_equal 'absent', result.data[:correction].from_status
    assert_equal 1, AttendanceCorrection.where(attendance_id: attendance.id).count
  end

  def test_the_same_status_is_refused
    Attendance.create(
      student_id: @student.id, schedule_id: @schedule.id,
      attendance_date: NOW.to_date, status: 'present'
    )

    result = correct(status: 'present', reason: 'Sudah benar')

    assert_failure(result, 'status_unchanged', 422)
  end

  def test_reason_is_required
    result = correct(reason: '   ')

    assert_failure(result, 'reason_required', 422)
  end

  def test_reason_has_a_length_limit
    result = correct(reason: 'a' * 501)

    assert_failure(result, 'reason_too_long', 422)
  end

  def test_an_unknown_status_is_refused
    result = correct(status: 'holiday')

    assert_failure(result, 'invalid_status', 422)
  end

  def test_a_student_from_another_group_is_refused
    result = correct(student_id: @outsider.id)

    assert_failure(result, 'student_not_enrolled', 422)
  end

  def test_a_lesson_that_does_not_run_that_day_is_refused
    result = correct(date: (NOW.to_date - 1).iso8601)

    assert_failure(result, 'lesson_not_on_date', 422)
  end

  def test_a_future_date_is_refused
    result = correct(date: (NOW.to_date + 1).iso8601)

    assert_failure(result, 'future_date', 422)
  end

  def test_another_teacher_is_refused
    result = correct(user: @other_user)

    assert_failure(result, 'forbidden', 403)
  end

  def test_an_unknown_schedule_is_refused
    result = correct(schedule_id: 999_999)

    assert_failure(result, 'schedule_not_found', 404)
  end

  private

  def correct(user: @user, status: 'present', reason: 'Orang tua menelepon',
              student_id: @student.id, schedule_id: @schedule.id,
              date: NOW.to_date.iso8601)
    Teaching::CorrectAttendanceService.call(
      user: user,
      params: {
        'schedule_id' => schedule_id,
        'student_id' => student_id,
        'date' => date,
        'status' => status,
        'reason' => reason
      },
      now: NOW
    )
  end

  def assert_failure(result, code, status)
    assert result.failure?, "expected failure #{code}"
    assert_equal [code], result.errors
    assert_equal status, result.status
  end
end
