class SchedulesController < Controller
  def index
    authorize!('admin')
    json_response(Schedules::WriteService.list(request.params).map { |record| ScheduleSerializer.render_as_hash(record) })
  end

  def create
    authorize!('admin')
    render_service(Schedules::WriteService.call(:create, body: parse_json_object))
  end

  def update
    authorize!('admin')
    render_service(Schedules::WriteService.call(:update, id: params[:id], body: parse_json_object))
  end

  def destroy
    authorize!('admin')
    result = Schedules::WriteService.call(:destroy, id: params[:id])
    return render_service(result) unless result.success?

    response.status = 204
    ''
  end
end
