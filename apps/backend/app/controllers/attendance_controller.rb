# Controller for student attendance
class AttendanceController < Controller
  # GET /api/attendances
  def index
    student = Student.for_user(params[:user_id])
    return halt_error(403, 'Only students have attendance history') unless student

    attendances = student.attendances_dataset.eager(schedule: :subject).reverse(:attendance_date).all
    json_response(AttendanceSerializer.render(attendances))
  end

  # POST /api/attendances
  def create
    result = CheckInService.call(user_id: params[:user_id], schedule_id: parse_json['schedule_id'])

    if result.success?
      json_response(AttendanceSerializer.render(result.attendance), status: 201)
    else
      halt_error(422, result.errors)
    end
  end
end
