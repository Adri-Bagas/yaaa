require_relative 'test_helper'

class TeachingTodayTest < PostgresTest
  NOW = Time.new(2026, 12, 9, 7, 30, 0, '+07:00') # Wednesday

  def setup
    super
    @academic_year = create_academic_year
    @group = create_group(academic_year: @academic_year, name: '7A')
    @other_group = create_group(academic_year: @academic_year, name: '7B')
    @room = create_room
    @subject = create_subject
    @user, @teacher = create_teacher_user
    @other_user, @other_teacher = create_teacher_user(name: 'Bu Sari')
    @student = create_student
    create_enrollment(student: @student, group: @group, academic_year: @academic_year)
    @schedule = create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @teacher,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 7, 0), end_time: Time.new(2000, 1, 1, 7, 40)
    )
    create_schedule(
      group: @other_group, room: @room, subject: @subject, teacher: @other_teacher,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 7, 0), end_time: Time.new(2000, 1, 1, 7, 40)
    )
  end

  def test_returns_only_the_callers_lessons_on_the_date
    result = Teaching::TodayService.call(user: @user, now: NOW)

    assert result.success?
    assert_equal [@schedule.id], result.data[:lessons].map { |lesson| lesson[:schedule].id }
    assert_equal NOW.to_date, result.data[:date]
    assert_equal 1, result.data[:lessons].first[:period]
    assert_equal 'closed', result.data[:lessons].first[:schedule].window_state(NOW.to_date, NOW)
  end

  def test_periods_count_the_groups_whole_day_including_other_teachers
    create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @other_teacher,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 6, 0), end_time: Time.new(2000, 1, 1, 6, 40)
    )

    result = Teaching::TodayService.call(user: @user, now: NOW)

    assert_equal 2, result.data[:lessons].first[:period]
  end

  def test_counts_enrolled_students_by_status_and_none
    Attendance.create(
      student_id: @student.id, schedule_id: @schedule.id,
      attendance_date: NOW.to_date, status: 'present'
    )
    second = create_student(name: 'Siti Aminah')
    create_enrollment(student: second, group: @group, academic_year: @academic_year)

    result = Teaching::TodayService.call(user: @user, now: NOW)
    counts = result.data[:lessons].first[:counts]

    assert_equal 2, counts[:total]
    assert_equal 1, counts[:present]
    assert_equal 1, counts[:none]
  end

  def test_a_lesson_on_another_day_is_not_listed
    Schedule[@schedule.id].update(day_of_week: 4)

    result = Teaching::TodayService.call(user: @user, now: NOW)

    assert result.success?
    assert_empty result.data[:lessons]
  end

  def test_future_date_is_refused
    result = Teaching::TodayService.call(user: @user, date: (NOW.to_date + 1).iso8601, now: NOW)

    assert_failure(result, 'future_date', 422)
  end

  def test_invalid_date_is_refused
    result = Teaching::TodayService.call(user: @user, date: 'not-a-date', now: NOW)

    assert_failure(result, 'invalid_date', 422)
  end

  def test_a_user_without_a_teacher_profile_is_refused
    student_user = @student.user

    result = Teaching::TodayService.call(user: student_user, now: NOW)

    assert_failure(result, 'teacher_profile_not_found', 403)
  end

  private

  def assert_failure(result, code, status)
    assert result.failure?, "expected failure #{code}"
    assert_equal [code], result.errors
    assert_equal status, result.status
  end
end
