require 'minitest/autorun'
require_relative 'support/fakes'
require_relative '../app/services/correct_attendance_service'

class CorrectAttendanceServiceTest < Minitest::Test
  NOW = Time.new(2026, 11, 24, 7, 40) # a Tuesday
  TODAY = NOW.to_date

  def setup
    Schedule.rows = [FakeSchedule.new(id: 5, teacher_id: 10, study_group_id: 1, day_of_week: 2, students: [100, 101])]
    Attendance.reset!
    AttendanceCorrection.reset!
  end

  def scope(teacher_id: 10, homeroom: []) =
    AccessScope.new(user_id: 7, teacher_id: teacher_id, taught_group_ids: [1], homeroom_group_ids: homeroom)

  def call(overrides = {}, scope: self.scope, **kw)
    overrides = overrides.merge(kw.transform_keys(&:to_s))
    params = { 'schedule_id' => 5, 'student_id' => 100, 'date' => TODAY.iso8601, 'status' => 'sick',
               'reason' => 'Surat dokter dari orang tua' }.merge(overrides)
    CorrectAttendanceService.call(scope: scope, params: params, now: NOW)
  end

  def test_reason_is_required
    result = call('reason' => '   ')
    refute result.success?
    assert_equal :invalid, result.code
    assert_empty AttendanceCorrection.rows
    assert_empty Attendance.rows
  end

  def test_first_status_for_a_student_who_has_not_checked_in
    result = call
    assert result.success?
    assert_equal 'sick', Attendance.rows.first.status
    log = AttendanceCorrection.rows.first
    assert_nil log.from_status, 'from is empty: the student had not checked in'
    assert_equal 'sick', log.to_status
    assert_equal 7, log.corrected_by
    assert_equal 'Surat dokter dari orang tua', log.reason
    assert_equal NOW, log.created_at
  end

  def test_changing_an_existing_status_logs_from_and_to
    Attendance.create(student_id: 100, schedule_id: 5, attendance_date: TODAY, status: 'absent')
    assert call('status' => 'late', 'reason' => 'Datang terlambat, lupa absen').success?
    assert_equal 'late', Attendance.rows.first.status
    assert_equal %w[absent late], AttendanceCorrection.rows.first.to_h.values_at(:from_status, :to_status)
  end

  def test_every_change_appends_to_the_log
    call('status' => 'sick')
    call('status' => 'present', 'reason' => 'Salah pilih')
    assert_equal [[nil, 'sick'], %w[sick present]], AttendanceCorrection.rows.map { |c| [c.from_status, c.to_status] }
  end

  def test_same_status_is_refused_without_a_log
    Attendance.create(student_id: 100, schedule_id: 5, attendance_date: TODAY, status: 'sick')
    refute call.success?
    assert_empty AttendanceCorrection.rows
  end

  def test_scoping
    other = scope(teacher_id: 11)
    result = call({}, scope: other)
    assert_equal :forbidden, result.code
    assert call({}, scope: scope(teacher_id: 11, homeroom: [1])).success?, 'the wali kelas may correct'
    assert_equal :forbidden, call({}, scope: AccessScope.new(user_id: 9, student_id: 100)).code
  end

  def test_rejects_bad_status_future_date_wrong_day_and_unknown_student
    assert_equal :invalid, call('status' => 'bolos').code
    assert_equal :invalid, call('date' => (TODAY + 7).iso8601).code
    assert_equal :invalid, call('date' => (TODAY - 1).iso8601).code, 'the lesson is on Tuesdays only'
    assert_equal :invalid, call('student_id' => 999).code
    assert_equal :not_found, call('schedule_id' => 404).code
    assert_equal :invalid, call('reason' => 'x' * 501).code
  end

  def test_past_meeting_of_the_same_lesson_can_be_corrected
    assert call('date' => (TODAY - 7).iso8601).success?
  end
end
