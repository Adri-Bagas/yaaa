# Controller for class schedules
class ScheduleController < Controller
  # GET /api/schedules
  # The student's weekly classes with attendance stats per class.
  def index
    student = Student.for_user(params[:user_id])
    return halt_error(403, 'Only students have schedules') unless student

    schedules = student.schedules_dataset.eager(:subject, :room, :teacher).order(:day_of_week, :start_time).all
    attendances = student.attendances_dataset.reverse(:attendance_date).all.group_by(&:schedule_id)

    json_response(schedules.map { |schedule| summary(schedule, attendances.fetch(schedule.id, [])) })
  end

  # GET /api/schedules/:id
  # One class with its stats and the three latest meetings.
  def show
    student = Student.for_user(params[:user_id])
    return halt_error(403, 'Only students have schedules') unless student

    schedule = student.schedules_dataset.eager(:subject, :room, :teacher).first(id: params[:id])
    return halt_error(404, 'Schedule not found') unless schedule

    attendances = student.attendances_dataset.where(schedule_id: schedule.id).reverse(:attendance_date).all
    json_response(summary(schedule, attendances).merge(
      recent: AttendanceSerializer.render_as_hash(attendances.first(3))
    ))
  end

  # GET /api/schedules/today
  # Today's classes for the logged-in student, with check-in state and today's attendance.
  def today
    student = Student.for_user(params[:user_id])
    return halt_error(403, 'Only students have schedules') unless student

    now = Time.now
    schedules = student.schedules_dataset.eager(:subject, :room).order(:start_time).all
                       .select { |schedule| schedule.on?(now.to_date) }
    attendances = Attendance.where(student_id: student.id, attendance_date: now.to_date).to_hash(:schedule_id)

    json_response(schedules.map do |schedule|
      attendance = attendances[schedule.id]
      basics(schedule).merge(
        window: schedule.window_on(now.to_date).state_at(now),
        attendance: attendance && AttendanceSerializer.render_as_hash(attendance)
      )
    end)
  end

  private

  def basics(schedule)
    {
      id: schedule.id,
      subject: schedule.subject&.name,
      room: schedule.room&.name,
      start_time: schedule.start_time.strftime('%H:%M'),
      end_time: schedule.end_time.strftime('%H:%M')
    }
  end

  # `attendances` must be this schedule's rows, newest first
  def summary(schedule, attendances)
    attended = attendances.select { |a| %w[present late].include?(a.status) }
    basics(schedule).merge(
      teacher: schedule.teacher&.name,
      day_of_week: schedule.day_of_week % 7,
      meetings: attendances.size,
      attended: attended.size,
      percent: attendances.empty? ? nil : (attended.size * 100.0 / attendances.size).round,
      last_attended_at: attended.first&.attendance_date&.iso8601
    )
  end
end
