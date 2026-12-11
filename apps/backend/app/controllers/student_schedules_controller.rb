# Student schedule endpoints.
class StudentSchedulesController < Controller
  # GET /api/schedules/today
  def today
    authorize!('student')

    result = Schedules::TodayService.call(user: current_user)
    return render_service(result) if result.failure?

    json_response(TodayLessonSerializer.render_as_hash(result.data))
  end

  # GET /api/schedules
  def index
    authorize!('student')

    result = Schedules::ListService.call(user: current_user)
    return render_service(result) if result.failure?

    json_response(ScheduleSummarySerializer.render_as_hash(result.data))
  end

  # GET /api/schedules/:id
  def show(id)
    authorize!('student')

    result = Schedules::DetailService.call(user: current_user, schedule_id: id)
    return render_service(result) if result.failure?

    detail = ScheduleSummarySerializer.render_as_hash(result.data[:summary])
    detail[:recent] = AttendanceSerializer.render_as_hash(result.data[:recent])
    json_response(detail)
  end
end
