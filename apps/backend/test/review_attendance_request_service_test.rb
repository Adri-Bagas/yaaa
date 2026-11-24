require 'minitest/autorun'
require_relative 'support/fakes'
require_relative '../app/services/review_attendance_request_service'

class ReviewAttendanceRequestServiceTest < Minitest::Test
  NOW = Time.new(2026, 11, 24, 9, 0)
  MON = Date.new(2026, 11, 23)
  TUE = Date.new(2026, 11, 24)

  def setup
    # Group 1: maths on Monday and Tuesday, science on Tuesday. Group 2 is someone else's.
    Schedule.rows = [
      FakeSchedule.new(id: 1, study_group_id: 1, teacher_id: 10, day_of_week: 1, students: [100]),
      FakeSchedule.new(id: 2, study_group_id: 1, teacher_id: 10, day_of_week: 2, students: [100]),
      FakeSchedule.new(id: 3, study_group_id: 1, teacher_id: 11, day_of_week: 2, students: [100]),
      FakeSchedule.new(id: 9, study_group_id: 2, teacher_id: 12, day_of_week: 2, students: [200])
    ]
    StudentEnrollment.groups = { 100 => 1, 200 => 2 }
    RequestAttendance.rows = [
      FakeRequest.new(id: 50, student_id: 100, start_date: MON, end_date: TUE, request_status: 'sick',
                      request_reason: 'Demam', status: 'on_review')
    ]
    Attendance.reset!
    AttendanceCorrection.reset!
  end

  def teacher = AccessScope.new(user_id: 7, teacher_id: 10, taught_group_ids: [1])
  def outsider = AccessScope.new(user_id: 8, teacher_id: 12, taught_group_ids: [2])
  def request = RequestAttendance.rows.first
  def status_of(schedule_id, date) = Attendance.locked(student_id: 100, schedule_id: schedule_id, date: date)&.status

  def test_plan_never_touches_present_or_late
    plan = ReviewAttendanceRequestService.plan(
      [[1, MON], [2, TUE], [3, TUE], [4, TUE], [5, TUE]],
      { [2, TUE] => 'present', [3, TUE] => 'late', [4, TUE] => 'absent', [5, TUE] => 'excused' }
    )
    assert_equal [[1, MON]], plan[:insert]
    assert_equal [[4, TUE]], plan[:overwrite]
    assert_equal [[2, TUE], [3, TUE], [5, TUE]], plan[:keep]
  end

  def test_approve_writes_each_lesson_in_range_and_keeps_present_and_late
    Attendance.create(student_id: 100, schedule_id: 2, attendance_date: TUE, status: 'present')
    Attendance.create(student_id: 100, schedule_id: 3, attendance_date: TUE, status: 'absent')

    result = ReviewAttendanceRequestService.approve(scope: teacher, request_id: 50, now: NOW)

    assert result.success?
    assert_equal 'sick', status_of(1, MON), 'no record yet: inserted'
    assert_equal 'present', status_of(2, TUE), 'present is never overwritten'
    assert_equal 'sick', status_of(3, TUE), 'auto-marked absent becomes sick'
    assert_equal 2, result.value[:written]
    assert_equal 1, result.value[:kept]
    assert_nil status_of(9, TUE), 'other groups are untouched'

    assert_equal 'accepted', request.status
    assert_equal 7, request.closed_by
    assert_equal NOW, request.closed_at
    inserted = Attendance.locked(student_id: 100, schedule_id: 1, date: MON)
    assert_equal 50, inserted.request_attendance_id
  end

  def test_overwriting_absent_is_logged
    Attendance.create(student_id: 100, schedule_id: 3, attendance_date: TUE, status: 'absent')
    ReviewAttendanceRequestService.approve(scope: teacher, request_id: 50, now: NOW)
    log = AttendanceCorrection.rows.first
    assert_equal %w[absent sick], [log.from_status, log.to_status]
    assert_equal 50, log.request_attendance_id
    assert_equal 1, AttendanceCorrection.rows.size
  end

  def test_reject_needs_a_reason_and_closes_the_request
    assert_equal :invalid, ReviewAttendanceRequestService.reject(scope: teacher, request_id: 50, reason: ' ').code
    assert_equal 'on_review', request.status

    result = ReviewAttendanceRequestService.reject(scope: teacher, request_id: 50, reason: 'Tidak ada surat', now: NOW)
    assert result.success?
    assert_equal 'rejected', request.status
    assert_equal 'Tidak ada surat', request.reject_reason
    assert_equal 7, request.closed_by
    assert_empty Attendance.rows
  end

  def test_only_teachers_of_the_students_group
    assert_equal :forbidden, ReviewAttendanceRequestService.approve(scope: outsider, request_id: 50, now: NOW).code
    assert_equal :forbidden, ReviewAttendanceRequestService.reject(scope: outsider, request_id: 50, reason: 'x', now: NOW).code
    assert_equal 'on_review', request.status
    assert_empty Attendance.rows
  end

  def test_a_request_is_reviewed_once
    ReviewAttendanceRequestService.approve(scope: teacher, request_id: 50, now: NOW)
    assert_equal :conflict, ReviewAttendanceRequestService.reject(scope: teacher, request_id: 50, reason: 'x', now: NOW).code
    assert_equal :not_found, ReviewAttendanceRequestService.approve(scope: teacher, request_id: 404, now: NOW).code
  end
end
