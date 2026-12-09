class SubjectsController < Controller
  def index
    authorize!('admin')
    json_response(Subject.active.order(:grade_level, :name).map { |record| SubjectSerializer.render_as_hash(record) })
  end

  def create
    authorize!('admin')
    render_service(Subjects::WriteService.call(:create, body: parse_json_object))
  end

  def update
    authorize!('admin')
    render_service(Subjects::WriteService.call(:update, id: params[:id], body: parse_json_object))
  end

  def destroy
    authorize!('admin')
    result = Subjects::WriteService.call(:destroy, id: params[:id])
    return render_service(result) unless result.success?

    response.status = 204
    ''
  end
end
