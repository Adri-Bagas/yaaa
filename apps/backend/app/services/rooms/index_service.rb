module Rooms
  class IndexService < Service
    private

    def perform
      rooms = Room.where(Sequel[:rooms][:deleted_at] => nil)
                  .left_join(:venues, id: Sequel[:rooms][:venue_id])
                  .select_all(:rooms)
                  .order(Sequel[:venues][:name], Sequel[:rooms][:name])
                  .eager(:venue)
                  .all

      success(RoomSerializer.render_as_hash(rooms))
    end
  end
end
