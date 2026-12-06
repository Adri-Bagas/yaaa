require "minitest/autorun"
require_relative "../lib/geofence"

class GeofenceTest < Minitest::Test
  LAT = -6.1754
  LON = 106.8272

  def offset_latitude(meters)
    LAT + (meters / 111_194.9)
  end

  def test_same_point_has_zero_distance
    assert_in_delta 0.0, Geofence.distance_meters(LAT, LON, LAT, LON), 0.001
  end

  def test_distance_is_in_metres
    distance = Geofence.distance_meters(LAT, LON, offset_latitude(50), LON)

    assert_in_delta 50.0, distance, 1.0
  end

  def test_inside_when_distance_minus_accuracy_fits
    state = Geofence.check(
      room_latitude: LAT,
      room_longitude: LON,
      radius: 50,
      latitude: offset_latitude(40),
      longitude: LON,
      accuracy: 10
    )

    assert_equal :inside, state
  end

  def test_outside_when_distance_minus_accuracy_exceeds_radius
    state = Geofence.check(
      room_latitude: LAT,
      room_longitude: LON,
      radius: 50,
      latitude: offset_latitude(70),
      longitude: LON,
      accuracy: 10
    )

    assert_equal :outside, state
  end

  def test_accuracy_above_one_hundred_metres_is_refused
    state = Geofence.check(
      room_latitude: LAT,
      room_longitude: LON,
      radius: 50,
      latitude: LAT,
      longitude: LON,
      accuracy: 100.1
    )

    assert_equal :inaccurate, state
  end

  def test_accuracy_at_exactly_one_hundred_metres_is_allowed
    state = Geofence.check(
      room_latitude: LAT,
      room_longitude: LON,
      radius: 50,
      latitude: LAT,
      longitude: LON,
      accuracy: 100
    )

    assert_equal :inside, state
  end

  def test_room_without_location_skips_the_check
    state = Geofence.check(
      room_latitude: nil,
      room_longitude: nil,
      radius: 50,
      latitude: LAT,
      longitude: LON,
      accuracy: 10
    )

    assert_equal :no_location, state
  end

  def test_missing_position_is_invalid
    state = Geofence.check(
      room_latitude: LAT,
      room_longitude: LON,
      radius: 50,
      latitude: nil,
      longitude: LON,
      accuracy: 10
    )

    assert_equal :invalid_location, state
  end
end
