# Pure distance and accuracy rules for a room's optional location check.
class Geofence
  # TECH DEBT(configs): geofence limits belong in the configs table.
  # EARTH_RADIUS_METERS is a physical constant and is not tunable.
  EARTH_RADIUS_METERS = 6_371_000.0
  MAX_ACCURACY_METERS = 100.0

  class << self
    # Haversine distance in metres between two latitude/longitude pairs.
    def distance_meters(latitude_a, longitude_a, latitude_b, longitude_b)
      lat1 = to_radians(latitude_a)
      lat2 = to_radians(latitude_b)
      delta_lat = to_radians(latitude_b - latitude_a)
      delta_lon = to_radians(longitude_b - longitude_a)

      a = (Math.sin(delta_lat / 2)**2) +
          (Math.cos(lat1) * Math.cos(lat2) * (Math.sin(delta_lon / 2)**2))
      EARTH_RADIUS_METERS * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a))
    end

    # :inside, :outside, :inaccurate, :no_location or :invalid_location.
    # A fix passes when its distance minus its accuracy fits inside the radius.
    def check(room_latitude:, room_longitude:, radius:, latitude:, longitude:, accuracy:)
      return :no_location if room_latitude.nil? || room_longitude.nil?

      lat = Float(latitude)
      lon = Float(longitude)
      acc = Float(accuracy)
      return :inaccurate if acc > MAX_ACCURACY_METERS

      distance = distance_meters(lat, lon, Float(room_latitude), Float(room_longitude))
      distance - acc <= Float(radius) ? :inside : :outside
    rescue ArgumentError, TypeError
      :invalid_location
    end

    private

    def to_radians(value)
      Float(value) * Math::PI / 180.0
    end
  end
end
