require_relative 'test_helper'

class MarkAbsentTest < PostgresTest
  # Wednesday. The lesson 07:00-07:40 is over at 07:50.
  DATE = Date.new(2026, 12, 9)
  OVER = Time.new(2026, 12, 9, 7, 50, 0, '+07:00')
  DURING = Time.new(2026, 12, 9, 7, 5, 0, '+07:00')
  BEFORE = Time.new(2026, 12, 9, 6, 45, 0, '+07:00')

  def setup
    super
    @academic_year = create_academic_year
    @group = create_group(academic_year: @academic_year, name: '7A')
    @room = create_room
    @subject = create_subject
    @teacher = create_teacher
    @student = create_student(name: 'Siti Aminah')
    create_enrollment(student: @student, group: @group, academic_year: @academic_year)
    @schedule = create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @teacher,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 7, 0), end_time: Time.new(2000, 1, 1, 7, 40)
    )
  end

  def test_marks_a_finished_lesson_absent
    result = mark

    assert result.success?
    assert_equal 1, result.data[:written]
    assert_equal 1, result.data[:lessons]

    attendance = attendance_for(@student)
    assert_equal 'absent', attendance.status
    assert_nil attendance.status_notes
    assert_equal DATE, attendance.attendance_date
  end

  def test_a_lesson_still_in_its_window_is_left_alone
    assert_equal 0, mark(now: DURING).data[:written]
    assert_empty attendances_for(@student)
  end

  def test_a_lesson_that_has_not_started_is_left_alone
    assert_equal 0, mark(now: BEFORE).data[:written]
    assert_empty attendances_for(@student)
  end

  def test_an_existing_check_in_is_kept
    Attendance.create(
      student_id: @student.id, schedule_id: @schedule.id,
      attendance_date: DATE, status: 'present'
    )

    assert_equal 0, mark.data[:written]
    assert_equal 'present', attendance_for(@student).status
  end

  def test_an_accepted_request_hides_the_absence
    create_request(student: @student, start_date: DATE, request_status: 'accepted')

    assert_equal 0, mark.data[:written]
    assert_empty attendances_for(@student)
  end

  def test_a_rejected_request_does_not_hide_the_absence
    create_request(student: @student, start_date: DATE, request_status: 'rejected')

    assert_equal 1, mark.data[:written]
    assert_equal 'absent', attendance_for(@student).status
  end

  def test_running_again_writes_nothing
    mark

    result = mark

    assert_equal 0, result.data[:written]
    assert_equal 1, attendances_for(@student).count
  end

  def test_a_lesson_on_another_day_is_not_touched
    @schedule.update(day_of_week: 4)

    assert_equal 0, mark.data[:written]
    assert_empty attendances_for(@student)
  end

  def test_a_student_of_another_group_is_not_touched
    other_group = create_group(academic_year: @academic_year, name: '7B')
    other_student = create_student(name: 'Budi')
    create_enrollment(student: other_student, group: other_group, academic_year: @academic_year)

    mark

    assert_equal 1, attendances_for(@student).count
    assert_empty attendances_for(other_student)
  end

  def test_every_finished_lesson_is_marked
    create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @teacher,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 6, 0), end_time: Time.new(2000, 1, 1, 6, 40)
    )

    assert_equal 2, mark.data[:written]
    assert_equal 2, attendances_for(@student).count
  end

  def test_a_past_date_can_be_backfilled
    result = mark(date: (DATE - 7).iso8601)

    assert result.success?
    assert_equal 1, result.data[:written]
    assert_equal 1, attendances_for(@student, date: DATE - 7).count
  end

  def test_a_soft_deleted_row_does_not_block_the_insert
    Attendance.create(
      student_id: @student.id, schedule_id: @schedule.id,
      attendance_date: DATE, status: 'absent', deleted_at: Time.now
    )

    assert_equal 1, mark.data[:written]
    assert_equal 1, attendances_for(@student).count
  end

  def test_a_future_date_marks_nothing
    result = mark(date: (DATE + 7).iso8601)

    assert result.success?
    assert_equal 0, result.data[:written]
    assert_empty attendances_for(@student, date: DATE + 7)
  end

  def test_an_invalid_date_is_refused
    result = mark(date: 'bukan-tanggal')

    assert result.failure?
    assert_equal ['invalid_date'], result.errors
    assert_equal 422, result.status
  end

  private

  def mark(date: nil, now: OVER)
    Attendances::MarkAbsentService.call(date: date, now: now)
  end

  def attendances_for(student, date: DATE)
    Attendance.active.where(student_id: student.id, attendance_date: date).all
  end

  def attendance_for(student)
    attendances_for(student).first
  end
end
