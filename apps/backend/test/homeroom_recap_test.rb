require_relative 'test_helper'

class HomeroomRecapTest < PostgresTest
  NOW = Time.new(2026, 12, 9, 12, 0, 0, '+07:00')

  def setup
    super
    @academic_year = create_academic_year(year: '2026/2027')
    @group = create_group(academic_year: @academic_year, name: '7A')
    @other_group = create_group(academic_year: @academic_year, name: '7B')
    @room = create_room
    @wali_user, @wali = create_teacher_user(name: 'Pak Wali')
    @other_user, = create_teacher_user(name: 'Bu Sari')
    @plain_user, = create_teacher_user(name: 'Pak Biasa')
    @group.update(homeroom_teacher_id: @wali.id)
    @other_group.update(homeroom_teacher_id: @other_user.teacher.id)

    @math = create_subject(name: 'Matematika')
    @science = create_subject(name: 'IPA')
    @student_a = create_student(name: 'Ahmad')
    @student_b = create_student(name: 'Bella')
    [@student_a, @student_b].each do |student|
      create_enrollment(student: student, group: @group, academic_year: @academic_year)
    end
    outsider = create_student(name: 'Cindy')
    create_enrollment(student: outsider, group: @other_group, academic_year: @academic_year)

    @math_lesson = create_schedule(
      group: @group, room: @room, subject: @math, teacher: @wali,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 7, 0), end_time: Time.new(2000, 1, 1, 7, 40)
    )
    @science_lesson = create_schedule(
      group: @group, room: @room, subject: @science, teacher: @wali,
      day_of_week: 3, start_time: Time.new(2000, 1, 1, 8, 0), end_time: Time.new(2000, 1, 1, 8, 40)
    )
    date = Date.new(2026, 12, 9)
    attendance(@student_a, @math_lesson, date, 'present')
    attendance(@student_a, @science_lesson, date, 'present')
    attendance(@student_b, @math_lesson, date, 'absent')
    attendance(@student_b, @science_lesson, date, 'present')
  end

  def test_groups_include_only_the_callers_homeroom_groups
    result = Homeroom::GroupListService.call(user: @wali_user)

    assert result.success?
    assert_equal [@group.id], result.data[:groups].map(&:id)
    assert_equal 2, result.data[:counts][@group.id]
  end

  def test_a_non_wali_is_refused_the_group_list
    result = Homeroom::GroupListService.call(user: @plain_user)

    assert_failure(result, 'forbidden', 403)
  end

  def test_recap_sorts_under_threshold_first_then_percent
    result = recap

    assert result.success?
    assert_equal [@student_b.id, @student_a.id], result.data[:students].map { |student| student[:id] }
    assert result.data[:students].first[:under_threshold]
    refute result.data[:students].last[:under_threshold]
    assert_equal 50, result.data[:students].first[:tally]['percent']
  end

  def test_subject_filter_narrows_student_tallies_only
    result = recap(subject_id: @math.id)

    assert result.success?
    by_id = result.data[:students].to_h { |student| [student[:id], student[:tally]] }
    assert_equal 1, by_id[@student_a.id]['total']
    assert_equal 1, by_id[@student_b.id]['total']
    assert_equal 2, result.data[:subjects].find { |subject| subject[:id] == @science.id }[:tally]['total']
    assert_equal 4, result.data[:dates].first[:tally]['total']
  end

  def test_recap_has_the_frontend_shape
    result = recap

    assert_equal @group.id, result.data[:group][:id]
    assert_equal Date.new(2026, 12, 9), result.data[:from]
    assert_equal 75, result.data[:threshold]
    assert_equal 'IPA', result.data[:subjects].first[:name]
    assert_equal 2, result.data[:subjects].first[:tally]['total']
  end

  def test_the_range_must_not_run_backwards
    result = recap(from: '2026-12-10', to: '2026-12-09')

    assert_failure(result, 'invalid_date_range', 422)
  end

  def test_the_range_is_capped_at_one_year
    result = recap(from: '2025-01-01', to: '2026-12-09')

    assert_failure(result, 'date_range_too_long', 422)
  end

  def test_an_invalid_date_is_refused
    result = recap(from: 'bukan-tanggal')

    assert_failure(result, 'invalid_date', 422)
  end

  def test_an_unknown_group_is_not_found
    result = recap(group_id: 999_999)

    assert_failure(result, 'group_not_found', 404)
  end

  def test_a_non_wali_of_the_group_is_refused
    result = recap(user: @other_user, group_id: @group.id)

    assert_failure(result, 'forbidden', 403)
  end

  def test_csv_has_the_header_and_a_utf8_bom
    data = recap.data
    csv = RecapSerializer.to_csv(data)

    assert csv.start_with?("\uFEFF")
    assert_includes csv, 'NIS,Nama,Pertemuan,Hadir,Terlambat,Izin,Sakit,Alpa,Kehadiran (%),Di bawah 75%'
    assert_includes csv, 'Bella'
    assert_includes csv, 'ya'
  end

  private

  def attendance(student, schedule, date, status)
    Attendance.create(
      student_id: student.id, schedule_id: schedule.id,
      attendance_date: date, status: status
    )
  end

  def recap(user: @wali_user, group_id: @group.id, from: '2026-12-09', to: '2026-12-09', subject_id: nil)
    Homeroom::RecapService.call(
      user: user, group_id: group_id, from: from, to: to,
      subject_id: subject_id, now: NOW
    )
  end

  def assert_failure(result, code, status)
    assert result.failure?, "expected failure #{code}"
    assert_equal [code], result.errors
    assert_equal status, result.status
  end
end
