module Admin
  class RoomCoordinates
    attr_reader :latitude, :longitude, :radius

    def initialize(body)
      @raw_latitude = body['latitude'].to_s.strip
      @raw_longitude = body['longitude'].to_s.strip
      raw_radius = body['radius'].to_s.strip
      @latitude = Float(@raw_latitude, exception: false)
      @longitude = Float(@raw_longitude, exception: false)
      @radius = raw_radius.empty? ? 50 : Integer(raw_radius, 10, exception: false)
    end

    def error
      unless (@raw_latitude.empty? && @raw_longitude.empty?) ||
             ((-90..90).cover?(latitude) && (-180..180).cover?(longitude))
        return 'invalid_coordinates'
      end

      'invalid_radius' unless (10..1000).cover?(radius)
    end
  end
end
