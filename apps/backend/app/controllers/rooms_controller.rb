class RoomsController < Controller
  def index
    authorize!('admin', 'staff')
    render_service(Rooms::IndexService.call)
  end

  def create
    authorize!('admin', 'staff')
    render_service(Rooms::CreateService.call(attributes: parse_json_object))
  end

  def update(id = params[:id])
    authorize!('admin', 'staff')
    render_service(Rooms::UpdateService.call(id: id, attributes: parse_json_object))
  end

  def destroy(id = params[:id])
    authorize!('admin', 'staff')
    render_service(Rooms::RemoveService.call(id: id))
  end
end
