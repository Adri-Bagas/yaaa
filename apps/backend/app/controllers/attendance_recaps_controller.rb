# School-wide attendance recap for the TU screens.
class AttendanceRecapsController < Controller
  # GET /api/admin/attendance-recap?study_group_id=&subject_id=
  def index
    authorize!('admin', 'staff')
    render_service(Attendances::SchoolRecapService.call(filters: request.params))
  end
end
