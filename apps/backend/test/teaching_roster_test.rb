require_relative 'test_helper'

class TeachingRosterTest < PostgresTest
  NOW = Time.new(2026, 12, 9, 7, 30, 0, '+07:00') # Wednesday

  def setup
    super
    @academic_year = create_academic_year
    @group = create_group(academic_year: @academic_year, name: '7A')
    @room = create_room
    @subject = create_subject
    @user, @teacher = create_teacher_user
    @other_user, = create_teacher_user(name: 'Bu Sari')
    @wali_user, @wali = create_teacher_user(name: 'Pak Wali')
    @group.update(homeroom_teacher_id: @wali.id)
    @student = create_student(name: 'Siti Aminah')
    @second = create_student(name: 'Budi')
    create_enrollment(student: @student, group: @group, academic_year: @academic_year)
    create_enrollment(student: @second, group: @group, academic_year: @academic_year)
    @schedule = create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @teacher,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 7, 0), end_time: Time.new(2000, 1, 1, 7, 40)
    )
  end

  def test_returns_enrolled_students_and_a_null_attendance
    result = roster

    assert result.success?
    assert_equal %w[Budi Siti\ Aminah], result.data[:students].map { |student| student[:name] }
    assert_nil result.data[:students].last[:attendance]
    assert_equal 1, result.data[:lesson][:period]
  end

  def test_returns_the_correction_trail_newest_first
    attendance = Attendance.create(
      student_id: @student.id, schedule_id: @schedule.id,
      attendance_date: NOW.to_date, status: 'sick', status_notes: 'Surat dokter'
    )
    AttendanceCorrection.create(
      attendance_id: attendance.id, from_status: nil, to_status: 'absent',
      reason: 'Sistem menandai alpa', corrected_by: @user.id,
      created_at: NOW - 3600
    )
    AttendanceCorrection.create(
      attendance_id: attendance.id, from_status: 'absent', to_status: 'sick',
      reason: 'Surat dokter', corrected_by: @user.id, created_at: NOW
    )

    result = roster
    student = result.data[:students].find { |row| row[:id] == @student.id }

    assert_equal 'sick', student[:attendance][:status]
    assert_equal %w[sick absent], student[:corrections].map(&:to_status)
  end

  def test_the_period_counts_the_groups_whole_day
    create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @other_user.teacher,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 6, 0), end_time: Time.new(2000, 1, 1, 6, 40)
    )

    result = roster

    assert_equal 2, result.data[:lesson][:period]
  end

  def test_the_wali_of_the_group_may_read_the_roster
    result = roster(user: @wali_user)

    assert result.success?
  end

  def test_another_teacher_is_refused
    result = roster(user: @other_user)

    assert_failure(result, 'forbidden', 403)
  end

  def test_unknown_schedule_is_refused
    result = roster(schedule_id: 999_999)

    assert_failure(result, 'schedule_not_found', 404)
  end

  def test_a_lesson_that_does_not_run_that_day_is_refused
    result = roster(date: (NOW.to_date - 1).iso8601)

    assert_failure(result, 'lesson_not_on_date', 422)
  end

  def test_future_date_is_refused
    result = roster(date: (NOW.to_date + 2).iso8601)

    assert_failure(result, 'future_date', 422)
  end

  private

  def roster(user: @user, schedule_id: @schedule.id, date: NOW.to_date.iso8601)
    Teaching::RosterService.call(
      user: user, schedule_id: schedule_id, date: date, now: NOW
    )
  end

  def assert_failure(result, code, status)
    assert result.failure?, "expected failure #{code}"
    assert_equal [code], result.errors
    assert_equal status, result.status
  end
end
