require_relative '../test_helper'

class TimetableTest < PostgresTest
  def setup
    super
    @academic_year = create_academic_year
    @group = create_group(academic_year: @academic_year, name: '7A')
    @room = create_room(location: true)
    @subject = create_subject
    @teacher = create_teacher
  end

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
    refute blank.location_provided?
    refute blank.radius_provided?

    assert_equal 'invalid_coordinates', Rooms::RoomCoordinates.new('latitude' => '10').error
    assert_equal 'invalid_coordinates', Rooms::RoomCoordinates.new('latitude' => '91', 'longitude' => '0').error
    %w[5 2000].each do |radius|
      assert_equal 'invalid_radius', Rooms::RoomCoordinates.new('radius' => radius).error
    end
    assert_nil Rooms::RoomCoordinates.new('latitude' => '-90', 'longitude' => '180', 'radius' => '1000').error
  end

  def test_creates_a_subject
    result = Subjects::CreateService.call(attributes: { 'name' => 'Fisika', 'grade_level' => 8 })

    assert result.success?
    assert_equal 201, result.status
    assert_equal 'Fisika', result.data[:name]
    assert_equal 8, result.data[:grade_level]
  end

  def test_refuses_a_duplicate_subject
    Subjects::CreateService.call(attributes: { 'name' => 'Kimia', 'grade_level' => 10 })
    result = Subjects::CreateService.call(attributes: { 'name' => 'Kimia', 'grade_level' => 10 })

    assert result.failure?
    assert_equal 409, result.status
    assert_equal ['subject_already_exists'], result.errors
  end

  def test_a_soft_deleted_subject_name_can_be_reused
    created = Subjects::CreateService.call(attributes: { 'name' => 'Biologi', 'grade_level' => 11 })
    assert Subjects::RemoveService.call(id: created.data[:id]).success?

    result = Subjects::CreateService.call(attributes: { 'name' => 'Biologi', 'grade_level' => 11 })
    assert result.success?
    assert_equal 201, result.status
  end

  def test_refuses_to_remove_a_subject_in_use
    schedule_attrs = schedule_attributes('subject_id' => @subject.id)
    assert Schedules::CreateService.call(attributes: schedule_attrs).success?

    result = Subjects::RemoveService.call(id: @subject.id)

    assert result.failure?
    assert_equal 409, result.status
    assert_equal ['subject_in_use'], result.errors
  end

  def test_creates_a_room_without_coordinates_and_default_radius
    result = Rooms::CreateService.call(attributes: { 'name' => 'Ruang 1', 'venue' => 'Gedung Baru' })

    assert result.success?
    assert_equal 201, result.status
    assert_equal 50, result.data[:radius]
    assert_nil result.data[:latitude]
    assert_nil result.data[:longitude]
  end

  def test_updating_a_room_without_coordinates_keeps_its_geofence
    room = create_room(location: true, radius: 100)

    result = Rooms::UpdateService.call(
      id: room.id,
      attributes: { 'name' => 'Ruang Pindah', 'venue' => room.venue.name }
    )

    assert result.success?
    assert_equal 'Ruang Pindah', result.data[:name]
    assert_equal 100, result.data[:radius]
    assert_in_delta(-6.1754, result.data[:latitude], 0.0001)
    assert_in_delta(106.8272, result.data[:longitude], 0.0001)
  end

  def test_refuses_a_duplicate_room_in_the_same_venue
    existing = create_room
    result = Rooms::CreateService.call(
      attributes: { 'name' => existing.name, 'venue' => existing.venue.name }
    )

    assert result.failure?
    assert_equal 409, result.status
    assert_equal ['room_already_exists'], result.errors
  end

  def test_rooms_of_the_same_venue_share_it
    Rooms::CreateService.call(attributes: { 'name' => 'Ruang A', 'venue' => 'Gedung C' })
    Rooms::CreateService.call(attributes: { 'name' => 'Ruang B', 'venue' => 'Gedung C' })

    assert_equal 1, Venue.active.where(name: 'Gedung C').count
  end

  def test_refuses_a_group_overlap
    assert Schedules::CreateService.call(attributes: schedule_attributes).success?

    result = Schedules::CreateService.call(
      attributes: schedule_attributes('start_time' => '07:20', 'end_time' => '08:00')
    )

    assert result.failure?
    assert_equal 409, result.status
    assert_equal ['schedule_overlaps_group'], result.errors
  end

  def test_refuses_a_teacher_overlap_across_groups
    other_group = create_group(academic_year: @academic_year, name: '7B')
    assert Schedules::CreateService.call(attributes: schedule_attributes).success?

    result = Schedules::CreateService.call(
      attributes: schedule_attributes('study_group_id' => other_group.id)
    )

    assert result.failure?
    assert_equal 409, result.status
    assert_equal ['schedule_overlaps_teacher'], result.errors
  end

  def test_back_to_back_lessons_are_allowed
    assert Schedules::CreateService.call(attributes: schedule_attributes).success?

    result = Schedules::CreateService.call(
      attributes: schedule_attributes('start_time' => '07:40', 'end_time' => '08:20')
    )

    assert result.success?
    assert_equal 201, result.status
  end

  def test_an_update_does_not_overlap_itself
    created = Schedules::CreateService.call(attributes: schedule_attributes)
    result = Schedules::UpdateService.call(id: created.data[:id], attributes: schedule_attributes)

    assert result.success?
    assert_equal 200, result.status
  end

  def test_an_unknown_reference_is_a_404
    result = Schedules::CreateService.call(
      attributes: schedule_attributes('study_group_id' => 999_999)
    )

    assert result.failure?
    assert_equal 404, result.status
    assert_equal ['study_group_not_found'], result.errors
  end

  def test_removing_a_lesson_soft_deletes_it
    created = Schedules::CreateService.call(attributes: schedule_attributes)

    result = Schedules::RemoveService.call(id: created.data[:id])

    assert result.success?
    assert_equal 204, result.status
    assert_empty Schedule.active.where(id: created.data[:id]).all
  end

  def test_listing_refuses_a_malformed_filter
    result = Schedules::IndexService.call(filters: { 'study_group_id' => 'abc' })

    assert result.failure?
    assert_equal 422, result.status
    assert_equal ['invalid_study_group_id'], result.errors
  end

  def test_lists_rooms_with_their_venue
    created = create_room
    result = Rooms::IndexService.call

    assert result.success?
    row = result.data.find { |room| room[:id] == created.id }
    assert_equal created.venue.name, row[:venue]
  end

  def test_lists_subjects_by_grade_then_name
    Subjects::CreateService.call(attributes: { 'name' => 'Sejarah', 'grade_level' => 8 })
    result = Subjects::IndexService.call

    assert result.success?
    keys = result.data.map { |subject| [subject[:grade_level], subject[:name]] }
    assert_equal keys.sort, keys
  end

  def test_lists_schedules_for_a_group
    created = Schedules::CreateService.call(attributes: schedule_attributes)
    result = Schedules::IndexService.call(filters: { 'study_group_id' => @group.id.to_s })

    assert result.success?
    assert_includes result.data.map { |schedule| schedule[:id] }, created.data[:id]
  end

  private

  def schedule_attributes(overrides = {})
    {
      'day_of_week' => 1,
      'start_time' => '07:00',
      'end_time' => '07:40',
      'study_group_id' => @group.id,
      'subject_id' => @subject.id,
      'teacher_id' => @teacher.id,
      'room_id' => @room.id
    }.merge(overrides)
  end
end
