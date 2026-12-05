# Controller for enrolling and removing students from study groups.
class EnrollmentsController < Controller
  # POST /api/admin/enrollments
  def create
    authorize!('admin')
    payload = parse_json_object

    result = Enrollments::CreateService.call(attributes: payload)
    if result.failure? && result.errors == ['enrollment_already_exists']
      result = Enrollments::UpdateService.call(attributes: payload)
    end

    render_service(result)
  end

  # DELETE /api/admin/enrollments/:id
  def destroy(id = params[:id])
    authorize!('admin')

    result = Enrollments::RemoveService.call(id: id)
    if result.success?
      response.status = 204
      ''
    else
      render_service(result)
    end
  end
end
