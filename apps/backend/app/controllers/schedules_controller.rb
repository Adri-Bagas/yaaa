class SchedulesController < Controller
  def index
    authorize!('admin', 'staff')
    render_service(Schedules::IndexService.call(filters: request.params))
  end

  def create
    authorize!('admin', 'staff')
    render_service(Schedules::CreateService.call(attributes: parse_json_object))
  end

  def update(id = params[:id])
    authorize!('admin', 'staff')
    render_service(Schedules::UpdateService.call(id: id, attributes: parse_json_object))
  end

  def destroy(id = params[:id])
    authorize!('admin', 'staff')
    render_service(Schedules::RemoveService.call(id: id))
  end
end
