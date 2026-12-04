module Admin
  class RoomsController < TimetableController
    def index
      authorize!('admin')
      json_response(RoomService.list.map { |record| RoomSerializer.render_as_hash(record) })
    end

    def create
      authorize!('admin')
      render_service(RoomService.call(:create, body: parse_json_object))
    end

    def update
      authorize!('admin')
      render_service(RoomService.call(:update, id: params[:id], body: parse_json_object))
    end

    def destroy
      authorize!('admin')
      destroy_record { RoomService.call(:destroy, id: params[:id]) }
    end
  end
end
