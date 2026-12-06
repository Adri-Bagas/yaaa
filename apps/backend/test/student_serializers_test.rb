require "minitest/autorun"
require "date"
require "time"
require "blueprinter"
require_relative "../lib/attendance_stats"
require_relative "../app/serializers/attendance_serializer"
require_relative "../app/serializers/today_lesson_serializer"
require_relative "../app/serializers/schedule_summary_serializer"

class StudentSerializersTest < Minitest::Test
  FakeSubject = Struct.new(:name)
  FakeRoom = Struct.new(:name, :location)
  FakeTeacher = Struct.new(:name)
  FakeSchedule = Struct.new(:id, :subject, :room, :teacher, :day_of_week, :start_time, :end_time)
  FakeAttendance = Struct.new(:id, :schedule_id, :schedule, :status, :attendance_date, :check_in_time)
  FakeWindow = Struct.new(:state)
  FakeStats = Struct.new(:meetings, :attended, :percent, :last_attended_at)

  def schedule(day_of_week: 1)
    FakeSchedule.new(
      7,
      FakeSubject.new("Matematika"),
      FakeRoom.new("7A", "(106.8272,-6.1754)"),
      FakeTeacher.new("Budi Santoso"),
      day_of_week,
      Time.new(2000, 1, 1, 19, 43),
      Time.new(2000, 1, 1, 20, 23)
    )
  end

  def attendance(schedule)
    FakeAttendance.new(
      4,
      schedule.id,
      schedule,
      "late",
      Date.new(2026, 12, 5),
      Time.new(2026, 12, 5, 19, 52, 38, "+07:00")
    )
  end

  def test_today_lesson_shape
    item = {
      schedule: schedule,
      window: FakeWindow.new(:open),
      attendance: nil,
      needs_location: true
    }

    hash = TodayLessonSerializer.render_as_hash(item)

    assert_equal 7, hash[:id]
    assert_equal "Matematika", hash[:subject]
    assert_equal "7A", hash[:room]
    assert_equal true, hash[:needs_location]
    assert_equal "19:43", hash[:start_time]
    assert_equal "20:23", hash[:end_time]
    assert_equal "open", hash[:window]
    assert_nil hash[:attendance]
  end

  def test_today_lesson_with_attendance
    lesson = schedule
    item = {
      schedule: lesson,
      window: FakeWindow.new(:open),
      attendance: attendance(lesson),
      needs_location: true
    }

    hash = TodayLessonSerializer.render_as_hash(item)

    assert_equal 4, hash[:attendance][:id]
    assert_equal "late", hash[:attendance][:status]
    assert_equal "2026-12-05T19:52:38+07:00", hash[:attendance][:check_in_time]
  end

  def test_schedule_summary_shape
    stats = FakeStats.new(3, 2, 67, "2026-12-02")
    hash = ScheduleSummarySerializer.render_as_hash({ schedule: schedule, stats: stats })

    assert_equal 7, hash[:id]
    assert_equal "Matematika", hash[:subject]
    assert_equal "7A", hash[:room]
    assert_equal "Budi Santoso", hash[:teacher]
    assert_equal 1, hash[:day_of_week]
    assert_equal "19:43", hash[:start_time]
    assert_equal "20:23", hash[:end_time]
    assert_equal 3, hash[:meetings]
    assert_equal 2, hash[:attended]
    assert_equal 67, hash[:percent]
    assert_equal "2026-12-02", hash[:last_attended_at]
  end

  def test_sunday_is_zero_in_the_api
    hash = ScheduleSummarySerializer.render_as_hash({
                                                      schedule: schedule(day_of_week: 7),
                                                      stats: FakeStats.new(0, 0, nil, nil)
                                                    })

    assert_equal 0, hash[:day_of_week]
    assert_nil hash[:percent]
    assert_nil hash[:last_attended_at]
  end

  def test_attendance_serializer_uses_full_iso_timestamp
    lesson = schedule
    hash = AttendanceSerializer.render_as_hash(attendance(lesson))

    assert_equal 4, hash[:id]
    assert_equal 7, hash[:schedule_id]
    assert_equal "Matematika", hash[:subject]
    assert_equal "late", hash[:status]
    assert_equal "2026-12-05", hash[:attendance_date]
    assert_equal "2026-12-05T19:52:38+07:00", hash[:check_in_time]
  end
end
