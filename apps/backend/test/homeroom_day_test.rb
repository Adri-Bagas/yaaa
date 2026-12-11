require_relative 'test_helper'

class HomeroomDayTest < PostgresTest
  NOW = Time.new(2026, 12, 9, 12, 0, 0, '+07:00')
  DATE = Date.new(2026, 12, 9)

  def setup
    super
    @academic_year = create_academic_year
    @group = create_group(academic_year: @academic_year, name: '7A')
    @room = create_room
    @wali_user, @wali = create_teacher_user(name: 'Pak Wali')
    @other_user, = create_teacher_user(name: 'Bu Sari')
    @group.update(homeroom_teacher_id: @wali.id)
    @subject = create_subject
    @student = create_student(name: 'Siti Aminah')
    create_enrollment(student: @student, group: @group, academic_year: @academic_year)
    @first = create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @wali,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 9, 0), end_time: Time.new(2000, 1, 1, 9, 40)
    )
    @second = create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @wali,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 7, 0), end_time: Time.new(2000, 1, 1, 7, 40)
    )
  end

  def test_numbers_periods_in_start_time_order_and_keys_statuses_by_schedule
    Attendance.create(
      student_id: @student.id, schedule_id: @second.id,
      attendance_date: DATE, status: 'present'
    )

    result = day

    assert result.success?
    assert_equal [@second.id, @first.id], result.data[:lessons].map { |lesson| lesson[:id] }
    assert_equal [1, 2], result.data[:lessons].map { |lesson| lesson[:period] }
    assert_equal({ @second.id => 'present' }, result.data[:students].first[:statuses])
  end

  def test_an_invalid_date_is_refused
    result = day(date: 'bukan-tanggal')

    assert_failure(result, 'invalid_date', 422)
  end

  def test_a_non_wali_is_refused
    result = day(user: @other_user)

    assert_failure(result, 'forbidden', 403)
  end

  def test_an_unknown_group_is_not_found
    result = day(group_id: 999_999)

    assert_failure(result, 'group_not_found', 404)
  end

  private

  def day(user: @wali_user, group_id: @group.id, date: DATE.iso8601)
    Homeroom::DayService.call(user: user, group_id: group_id, date: date)
  end

  def assert_failure(result, code, status)
    assert result.failure?, "expected failure #{code}"
    assert_equal [code], result.errors
    assert_equal status, result.status
  end
end
