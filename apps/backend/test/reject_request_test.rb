require_relative 'test_helper'

class RejectRequestTest < PostgresTest
  NOW = Time.new(2026, 12, 9, 9, 0, 0, '+07:00')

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
    create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @teacher,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 7, 0), end_time: Time.new(2000, 1, 1, 7, 40)
    )
    @request = create_request(student: @student)
  end

  def test_records_the_reason_and_the_closer
    result = reject(reason: 'Surat kurang jelas')

    assert result.success?
    request = result.data[:request]
    assert_equal 'rejected', request.request_status
    assert_equal 'Surat kurang jelas', request.reject_reason
    assert_equal @user.id, request.closed_by
    assert_equal NOW, request.closed_at
  end

  def test_the_reason_is_required
    result = reject(reason: '  ')

    assert_failure(result, 'reason_required', 422)
  end

  def test_the_reason_has_a_length_limit
    result = reject(reason: 'a' * 501)

    assert_failure(result, 'reason_too_long', 422)
  end

  def test_an_already_processed_request_is_refused
    @request.update(request_status: 'accepted', closed_by: @user.id, closed_at: NOW)

    result = reject(reason: 'Terlambat')

    assert_failure(result, 'request_already_processed', 409)
  end

  def test_an_unrelated_teacher_is_refused
    result = reject(user: @other_user)

    assert_failure(result, 'forbidden', 403)
  end

  private

  def reject(user: @user, reason: 'Surat kurang jelas')
    Attendances::RejectRequestService.call(
      user: user, request_id: @request.id, reason: reason, now: NOW
    )
  end

  def assert_failure(result, code, status)
    assert result.failure?, "expected failure #{code}"
    assert_equal [code], result.errors
    assert_equal status, result.status
  end
end
