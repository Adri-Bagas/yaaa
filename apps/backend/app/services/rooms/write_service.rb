module Rooms
  class WriteService < Service
    def initialize(action, id: nil, body: {})
      @action = action
      @id = id
      @body = body
    end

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

    def perform
      @action == :destroy ? destroy : save
    rescue Sequel::ValidationFailed, Sequel::CheckConstraintViolation
      failure("invalid_room", status: 422)
    rescue Sequel::UniqueConstraintViolation, Sequel::ForeignKeyConstraintViolation
      failure("room_conflict", status: 409)
    end

    def dataset
      Room.active
    end

    def save
      name = @body['name']
      venue_name = @body['venue']
      return failure('room_name_required', status: 422) unless name.is_a?(String) && !name.strip.empty?
      return failure('venue_name_required', status: 422) unless venue_name.is_a?(String) && !venue_name.strip.empty?

      name = name.strip
      venue_name = venue_name.strip

      coordinates = RoomCoordinates.new(@body)
      error = coordinates.error
      return failure(error, status: 422) if error

      DB.transaction do
        record = dataset.for_update.first(id: @id) if @id
        return failure('room_not_found', status: 404) if @id && !record
        DB.run(Sequel.lit('SELECT pg_advisory_xact_lock(hashtext(?), hashtext(?))', 'yaaa:venue', venue_name))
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
        success(RoomSerializer.render_as_hash(room), status: @id ? 200 : 201)
      end
    end

    def destroy
      DB.transaction do
        record = dataset.for_update.first(id: @id)
        return failure('room_not_found', status: 404) unless record
        return failure('room_in_use', status: 409) if Schedule.active.where(room_id: record.id).any?

        record.update(deleted_at: Time.now)
        success(status: 204)
      end
    end
  end
end
