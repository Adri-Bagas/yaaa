module Rooms
  # Updates a room. Omitted coordinates and radius keep their stored values,
  # so a rename cannot wipe the room's geofence.
  class UpdateService < Service
    include Concerns::Attributes
    include Attributes

    def initialize(id:, attributes:)
      @id = id
      @attributes = attributes.is_a?(Hash) ? attributes : {}
    end

    private

    def perform
      room = Room.active.first(id: @id)
      return failure('room_not_found', status: 404) unless room

      attrs, coordinates, error = room_attributes(@attributes)
      return error if error

      changes = { name: attrs[:name], venue_id: find_or_create_venue(attrs[:venue]).id }
      changes[:radius] = coordinates.radius if coordinates.radius_provided?
      changes[:location] = point_for(coordinates) if coordinates.location_provided?

      room.update(changes)
      success(RoomSerializer.render_as_hash(reload_room(room)), status: 200)
    rescue Sequel::UniqueConstraintViolation
      failure('room_already_exists', status: 409)
    end
  end
end
