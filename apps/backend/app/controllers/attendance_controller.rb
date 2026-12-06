# Student attendance endpoints.
class AttendanceController < Controller
  # GET /api/attendances
  def index
    authorize!('student')

    result = Attendances::HistoryService.call(user: current_user)
    return render_service(result) if result.failure?

    json_response(AttendanceSerializer.render_as_hash(result.data))
  end

  # POST /api/attendances
  def create
    authorize!('student')
    data = parse_json_object

    result = Attendances::CheckInService.call(
      user: current_user,
      schedule_id: data['schedule_id'],
      latitude: data['latitude'],
      longitude: data['longitude'],
      accuracy: data['accuracy']
    )
    return render_service(result) if result.failure?

    json_response(AttendanceSerializer.render_as_hash(result.data), status: result.status)
  end
end
