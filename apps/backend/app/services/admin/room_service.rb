module Admin
  class RoomService < TimetableService
    def self.with_coordinates(rooms)
      rooms.select_all(:rooms).select_append(
        Sequel.lit('(rooms.location)[0] AS longitude'),
        Sequel.lit('(rooms.location)[1] AS latitude')
      )
    end

    def self.list
      rooms = Room.where(Sequel[:rooms][:deleted_at] => nil)
      with_coordinates(rooms.left_join(:venues, id: Sequel[:rooms][:venue_id]))
        .order(Sequel[:venues][:name], Sequel[:rooms][:name]).eager(:venue)
    end

    private

    def resource
      'room'
    end

    def dataset
      Room.active
    end

    def save(record)
      name = @body['name']
      venue_name = @body['venue']
      return failure('room_name_required', status: 422) unless name.is_a?(String) && !name.strip.empty?
      return failure('venue_name_required', status: 422) unless venue_name.is_a?(String) && !venue_name.strip.empty?

      name = name.strip
      venue_name = venue_name.strip

      coordinates = RoomCoordinates.new(@body)
      error = coordinates.error
      return failure(error, status: 422) if error

      venue = Venue.active.order(:id).first(name: venue_name)
      if venue
        duplicates = dataset.where(name: name, venue_id: venue.id)
        duplicates = duplicates.exclude(id: record.id) if record
        return failure('room_already_exists', status: 409) unless duplicates.empty?
      else
        venue = Venue.create(name: venue_name, radius: coordinates.radius,
                             location: Sequel.function(:point, coordinates.longitude || 0, coordinates.latitude || 0))
      end

      location = Sequel.function(:point, coordinates.longitude, coordinates.latitude) if coordinates.latitude
      attrs = { name: name, venue_id: venue.id, radius: coordinates.radius, location: location }
      record ||= Room.new
      record.set(attrs).save
      room = self.class.with_coordinates(dataset).first(id: record.id)
      saved(RoomSerializer.render_as_hash(room))
    end

    def destroy(record)
      return failure('room_in_use', status: 409) if Schedule.active.where(room_id: record.id).any?

      soft_delete(record)
    end
  end
end
