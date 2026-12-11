require_relative 'test_helper'

class ReviewRequestsTest < PostgresTest
  def setup
    super
    @academic_year = create_academic_year
    @group = create_group(academic_year: @academic_year, name: '7A')
    @other_group = create_group(academic_year: @academic_year, name: '7B')
    @room = create_room
    @subject = create_subject
    @user, @teacher = create_teacher_user
    @other_user, @other_teacher = create_teacher_user(name: 'Bu Sari')
    @student = create_student(name: 'Siti Aminah')
    @outsider = create_student(name: 'Bukan Siswa')
    create_enrollment(student: @student, group: @group, academic_year: @academic_year)
    create_enrollment(student: @outsider, group: @other_group, academic_year: @academic_year)
    create_schedule(
      group: @group, room: @room, subject: @subject, teacher: @teacher,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 7, 0), end_time: Time.new(2000, 1, 1, 7, 40)
    )
  end

  def test_lists_only_requests_from_visible_groups
    visible = create_request(student: @student)
    create_request(student: @outsider)

    result = Attendances::ReviewListService.call(user: @user)

    assert result.success?
    assert_equal [visible.id], result.data[:requests].map(&:id)
    assert_equal({ @student.id => '7A' }, result.data[:group_names])
  end

  def test_on_review_is_ordered_oldest_first
    newer = create_request(student: @student, start_date: Date.new(2026, 12, 9))
    newer.update(created_at: Time.new(2026, 12, 9, 8, 0))
    older = create_request(student: @student, start_date: Date.new(2026, 12, 8))
    older.update(created_at: Time.new(2026, 12, 8, 8, 0))

    result = Attendances::ReviewListService.call(user: @user)

    assert_equal [older.id, newer.id], result.data[:requests].map(&:id)
  end

  def test_closed_lists_accepted_and_rejected_newest_closed_first
    accepted = create_request(
      student: @student, request_status: 'accepted',
      closed_at: Time.new(2026, 12, 8, 10, 0), closed_by: @user
    )
    rejected = create_request(
      student: @student, request_status: 'rejected',
      closed_at: Time.new(2026, 12, 9, 10, 0), closed_by: @user
    )
    create_request(student: @student, request_status: 'on_review')

    result = Attendances::ReviewListService.call(user: @user, status: 'closed')

    assert_equal [rejected.id, accepted.id], result.data[:requests].map(&:id)
  end

  def test_a_user_without_a_teacher_profile_is_refused
    result = Attendances::ReviewListService.call(user: @student.user)

    assert_failure(result, 'teacher_profile_not_found', 403)
  end

  def test_detail_is_visible_to_a_teacher_of_the_group
    request = create_request(student: @student)

    result = Attendances::ReviewDetailService.call(user: @user, request_id: request.id)

    assert result.success?
    assert_equal request.id, result.data[:request].id
    assert_equal '7A', result.data[:study_group]
  end

  def test_detail_is_refused_to_an_unrelated_teacher
    request = create_request(student: @student)

    result = Attendances::ReviewDetailService.call(user: @other_user, request_id: request.id)

    assert_failure(result, 'forbidden', 403)
  end

  def test_detail_is_refused_for_an_unknown_or_deleted_request
    request = create_request(student: @student)
    request.update(deleted_at: Time.now)

    result = Attendances::ReviewDetailService.call(user: @user, request_id: request.id)

    assert_failure(result, 'request_not_found', 404)
  end

  private

  def assert_failure(result, code, status)
    assert result.failure?, "expected failure #{code}"
    assert_equal [code], result.errors
    assert_equal status, result.status
  end
end
