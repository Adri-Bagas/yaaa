module Rooms
  # Creates a room and, when the venue name is new, the venue itself.
  # Uniqueness of (name, venue) is enforced by a partial unique index.
  class CreateService < Service
    include Concerns::Attributes
    include Attributes

    def initialize(attributes:)
      @attributes = attributes.is_a?(Hash) ? attributes : {}
    end

    private

    def perform
      parsed, coordinates, error = room_attributes(@attributes)
      return error if error

      venue = find_or_create_venue(parsed[:venue])
      attrs = { name: parsed[:name], venue_id: venue.id, radius: coordinates.radius }
      attrs[:location] = point_for(coordinates) if coordinates.location_provided?

      room = Room.create(attrs)
      success(RoomSerializer.render_as_hash(reload_room(room)), status: 201)
    rescue Sequel::UniqueConstraintViolation
      failure('room_already_exists', status: 409)
    end
  end
end
