module Rooms
  # Soft-deletes a room. The row lock keeps a schedule from being created for
  # the room between the in-use check and the delete.
  class RemoveService < Service
    def initialize(id:)
      @id = id
    end

    private

    def perform
      result = nil

      DB.transaction do
        room = Room.active.for_update.first(id: @id)
        if room.nil?
          result = failure('room_not_found', status: 404)
        elsif Schedule.active.where(room_id: room.id).any?
          result = failure('room_in_use', status: 409)
        else
          room.update(deleted_at: Time.now)
          result = success(status: 204)
        end
      end

      result
    end
  end
end
