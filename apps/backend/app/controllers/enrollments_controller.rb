# Controller for enrolling and removing students from study groups.
class EnrollmentsController < Controller
  # POST /api/admin/enrollments
  def create
    authorize!('admin', 'staff')
    payload = parse_json_object

    result = Enrollments::CreateService.call(attributes: payload)
    result = Enrollments::UpdateService.call(attributes: payload) if duplicate_enrollment?(result)

    render_service(result)
  end

  # DELETE /api/admin/enrollments/:id
  def destroy(id = params[:id])
    authorize!('admin', 'staff')

    result = Enrollments::RemoveService.call(id: id)
    if result.success?
      response.status = 204
      ''
    else
      render_service(result)
    end
  end

  private

  # The student already has an enrollment in that academic year, so the request
  # is a move/reactivation rather than a new enrollment.
  def duplicate_enrollment?(result)
    result.failure? && result.errors.include?(Enrollments::CreateService::DUPLICATE_ERROR)
  end
end
