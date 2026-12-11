module Rooms
  # Shared input parsing for room writes.
  module Attributes
    private

    def room_attributes(body)
      name = body['name']
      venue = body['venue']
      return [nil, nil, failure('room_name_required', status: 422)] unless name.is_a?(String) && !name.strip.empty?
      return [nil, nil, failure('venue_name_required', status: 422)] unless venue.is_a?(String) && !venue.strip.empty?

      coordinates = RoomCoordinates.new(body)
      error = coordinates.error
      return [nil, nil, failure(error, status: 422)] if error

      [{ name: name.strip, venue: venue.strip }, coordinates, nil]
    end

    def point_for(coordinates)
      Sequel.function(:point, coordinates.longitude, coordinates.latitude)
    end

    # Venues are a name-only catalogue: the room owns the geofence, so the
    # venue row carries no radius or location.
    def find_or_create_venue(name)
      Venue.active.first(name: name) || Venue.create(name: name)
    rescue Sequel::UniqueConstraintViolation
      Venue.active.first(name: name)
    end

    def reload_room(room)
      Room.active.eager(:venue).first(id: room.id)
    end
  end
end
