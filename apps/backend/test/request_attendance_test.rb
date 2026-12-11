require_relative 'test_helper'

class RequestAttendanceTest < PostgresTest
  DATE = Date.new(2026, 12, 8)

  def test_dates_cover_an_explicit_range
    request = RequestAttendance.new(
      start_date: Date.new(2026, 12, 8),
      end_date: Date.new(2026, 12, 10)
    )

    assert_equal Date.new(2026, 12, 10), request.last_date
    assert_equal [Date.new(2026, 12, 8), Date.new(2026, 12, 9), Date.new(2026, 12, 10)], request.dates
  end

  def test_dates_fall_back_to_the_start_date
    request = RequestAttendance.new(start_date: Date.new(2026, 12, 8))

    assert_equal Date.new(2026, 12, 8), request.last_date
    assert_equal [Date.new(2026, 12, 8)], request.dates
  end

  def test_covering_finds_an_accepted_request_on_a_single_day
    student = create_student
    request = create_request(student: student, start_date: DATE, request_status: 'accepted')

    assert_equal [request.id], RequestAttendance.covering(DATE).select_map(:id)
  end

  def test_covering_finds_an_accepted_request_inside_its_range
    student = create_student
    request = create_request(
      student: student,
      start_date: DATE - 1,
      end_date: DATE + 1,
      request_status: 'accepted'
    )

    assert_equal [request.id], RequestAttendance.covering(DATE).select_map(:id)
    assert_empty RequestAttendance.covering(DATE + 2).select_map(:id)
    assert_empty RequestAttendance.covering(DATE - 2).select_map(:id)
  end

  def test_covering_ignores_a_request_still_on_review
    student = create_student
    create_request(student: student, start_date: DATE, request_status: 'on_review')

    assert_empty RequestAttendance.covering(DATE).select_map(:id)
  end

  def test_covering_ignores_a_rejected_or_deleted_request
    student = create_student
    create_request(student: student, start_date: DATE, request_status: 'rejected')
    deleted = create_request(student: student, start_date: DATE, request_status: 'accepted')
    deleted.update(deleted_at: Time.now)

    assert_empty RequestAttendance.covering(DATE).select_map(:id)
  end
end
