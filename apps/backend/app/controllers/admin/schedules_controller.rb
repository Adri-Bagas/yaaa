module Admin
  class SchedulesController < TimetableController
    def index
      authorize!('admin')
      json_response(ScheduleService.list(request.params).map { |record| ScheduleSerializer.render_as_hash(record) })
    end

    def create
      authorize!('admin')
      render_service(ScheduleService.call(:create, body: parse_json_object))
    end

    def update
      authorize!('admin')
      render_service(ScheduleService.call(:update, id: params[:id], body: parse_json_object))
    end

    def destroy
      authorize!('admin')
      destroy_record { ScheduleService.call(:destroy, id: params[:id]) }
    end
  end
end
