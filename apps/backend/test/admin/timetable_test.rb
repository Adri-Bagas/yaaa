require 'minitest/autorun'
require 'sequel'
require_relative '../../app/services/service'
require_relative '../../app/services/schedules/schedule_time'
require_relative '../../app/services/rooms/room_coordinates'
require_relative '../../app/services/schedules/schedule_overlap'
require_relative '../../app/services/schedules/write_service'

class TimetableTest < Minitest::Test
  def test_schedule_times
    assert_equal %w[07:00 07:40], Schedules::ScheduleTime.range('07.00', '07:40')
    %w[24:00 07:60 7:00].each { |time| assert_nil Schedules::ScheduleTime.normalize(time) }
    assert_nil Schedules::ScheduleTime.range('07:40', '07:00')
    assert_nil Schedules::ScheduleTime.range('07:40', '07:40')
  end

  def test_room_coordinates
    blank = Rooms::RoomCoordinates.new({})
    assert_nil blank.error
    assert_equal 50, blank.radius
    assert_equal 'invalid_coordinates', Rooms::RoomCoordinates.new('latitude' => '10').error
    assert_equal 'invalid_coordinates', Rooms::RoomCoordinates.new('latitude' => '91', 'longitude' => '0').error
    %w[5 2000].each do |radius|
      assert_equal 'invalid_radius', Rooms::RoomCoordinates.new('radius' => radius).error
    end
    assert_nil Rooms::RoomCoordinates.new('latitude' => '-90', 'longitude' => '180', 'radius' => '1000').error
  end

  def test_overlap_queries_use_strict_boundaries_and_group_priority
    db = Sequel.mock
    attrs = { day_of_week: 1, start_time: '07:40', end_time: '08:20', study_group_id: 2, teacher_id: 3 }
    db.fetch = [{ one: 1 }]
    assert_equal 'schedule_overlaps_group', Schedules::ScheduleOverlap.error(db[:schedules], attrs, excluding: 5)

    db.fetch = [[], [{ one: 1 }]]
    assert_equal 'schedule_overlaps_teacher', Schedules::ScheduleOverlap.error(db[:schedules], attrs)

    db.fetch = [[], []]
    assert_nil Schedules::ScheduleOverlap.error(db[:schedules], attrs)
    assert_match(/start_time < '08:20' AND end_time > '07:40'/, db.sqls.first)
  end

  def test_schedule_errors_for_missing_references_and_overlap
    db = Sequel.mock
    names = %i[StudyGroup Subject Teacher Room]
    body = {
      'day_of_week' => 1, 'start_time' => '07:00', 'end_time' => '07:40',
      'study_group_id' => 1, 'subject_id' => 2, 'teacher_id' => 3, 'room_id' => 4
    }
    errors = %w[study_group_not_found subject_not_found teacher_not_found room_not_found]

    names.each_with_index do |missing, index|
      result = with_schedule_models(db, names, missing) { Schedules::WriteService.call(:create, body: body) }
      assert_equal 404, result.status
      assert_equal [errors[index]], result.errors
    end

    db.fetch = [{ one: 1 }]
    result = with_schedule_models(db, names, nil) { Schedules::WriteService.call(:create, body: body) }
    assert_equal 409, result.status
    assert_equal ['schedule_overlaps_group'], result.errors
  end

  def test_invalid_schedule_time_returns_before_opening_a_transaction
    result = Schedules::WriteService.call(:create, body: {
      'day_of_week' => 1, 'start_time' => '07:40', 'end_time' => '07:00'
    })

    assert_equal 422, result.status
    assert_equal ['invalid_time'], result.errors
  end

  private

  def with_schedule_models(db, names, missing)
    constants = { DB: db, Schedule: Struct.new(:active).new(db[:schedules]) }
    names.each do |name|
      records = name == missing ? [] : [{ id: 1 }]
      constants[name] = Struct.new(:active).new(Sequel.mock(fetch: records)[:records])
    end
    previous = constants.keys.select { |name| Object.const_defined?(name, false) }
                        .to_h { |name| [name, Object.const_get(name, false)] }
    constants.each do |name, value|
      Object.send(:remove_const, name) if previous.key?(name)
      Object.const_set(name, value)
    end
    yield
  ensure
    constants.each_key { |name| Object.send(:remove_const, name) }
    previous.each { |name, value| Object.const_set(name, value) }
  end
end
