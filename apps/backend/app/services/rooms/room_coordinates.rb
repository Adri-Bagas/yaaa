module Rooms
  class RoomCoordinates
    DEFAULT_RADIUS = 50
    MIN_RADIUS = 10
    MAX_RADIUS = 1000

    attr_reader :latitude, :longitude, :radius

    def initialize(body)
      @raw_latitude = body['latitude'].to_s.strip
      @raw_longitude = body['longitude'].to_s.strip
      @raw_radius = body['radius'].to_s.strip
      @latitude = Float(@raw_latitude, exception: false)
      @longitude = Float(@raw_longitude, exception: false)
      @radius = @raw_radius.empty? ? DEFAULT_RADIUS : Integer(@raw_radius, 10, exception: false)
    end

    def location_provided?
      !@raw_latitude.empty? || !@raw_longitude.empty?
    end

    def radius_provided?
      !@raw_radius.empty?
    end

    def error
      return 'invalid_coordinates' if location_provided? && !(valid_latitude? && valid_longitude?)
      return 'invalid_radius' unless (MIN_RADIUS..MAX_RADIUS).cover?(radius)

      nil
    end

    private

    def valid_latitude?
      (-90..90).cover?(latitude)
    end

    def valid_longitude?
      (-180..180).cover?(longitude)
    end
  end
end
