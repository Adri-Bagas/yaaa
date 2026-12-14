# Teacher endpoints: today's lessons, a lesson roster and status corrections.
class TeachingController < Controller
  # GET /api/teacher/today?date=YYYY-MM-DD
  def today
    authorize!('teacher')

    result = Teaching::TodayService.call(user: current_user, date: params['date'])
    return render_service(result) if result.failure?

    data = result.data
    json_response({
      date: data[:date].iso8601,
      now: data[:now].iso8601,
      lessons: TeacherLessonSerializer.render_as_hash(data[:lessons])
    })
  end

  # GET /api/teacher/schedules/:id/roster?date=YYYY-MM-DD
  def roster
    authorize!('teacher')

    result = Teaching::RosterService.call(
      user: current_user,
      schedule_id: params[:id],
      date: params['date']
    )
    return render_service(result) if result.failure?

    data = result.data
    json_response({
      lesson: TeacherLessonSerializer.render_as_hash(data[:lesson]),
      now: data[:now].iso8601,
      students: data[:students].map do |student|
        student.merge(corrections: CorrectionSerializer.render_as_hash(student[:corrections]))
      end
    })
  end

  # GET /api/teacher/attendance-recap?study_group_id=&subject_id=
  def recap
    authorize!('teacher')

    result = Teaching::RecapService.call(user: current_user, filters: params)
    return render_service(result) if result.failure?

    json_response(result.data)
  end

  # PUT /api/teacher/attendances  { schedule_id, student_id, date, status, reason }
  def correct
    authorize!('teacher')

    result = Teaching::CorrectAttendanceService.call(user: current_user, params: parse_json_object)
    return render_service(result) if result.failure?

    attendance = result.data[:attendance]
    json_response({
      attendance: {
        id: attendance.id,
        status: attendance.status,
        check_in_time: attendance.check_in_time&.iso8601,
        notes: attendance.status_notes,
        request_attendance_id: attendance.request_attendance_id
      },
      correction: CorrectionSerializer.render_as_hash(result.data[:correction])
    })
  end
end
