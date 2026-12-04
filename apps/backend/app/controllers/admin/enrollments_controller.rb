module Admin
  # Controller for enrolling and removing students from study groups.
  class EnrollmentsController < Controller
    # POST /api/admin/enrollments
    def create
      authorize!('admin')
      render_service(Admin::EnrollStudentService.call(attributes: parse_json_object))
    end

    # DELETE /api/admin/enrollments/:id
    def destroy(id = params[:id])
      authorize!('admin')

      result = Admin::RemoveEnrollmentService.call(id: id)
      if result.success?
        response.status = 204
        ''
      else
        render_service(result)
      end
    end
  end
end
