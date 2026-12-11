class SubjectsController < Controller
  def index
    authorize!('admin')
    render_service(Subjects::IndexService.call)
  end

  def create
    authorize!('admin')
    render_service(Subjects::CreateService.call(attributes: parse_json_object))
  end

  def update(id = params[:id])
    authorize!('admin')
    render_service(Subjects::UpdateService.call(id: id, attributes: parse_json_object))
  end

  def destroy(id = params[:id])
    authorize!('admin')
    render_service(Subjects::RemoveService.call(id: id))
  end
end
