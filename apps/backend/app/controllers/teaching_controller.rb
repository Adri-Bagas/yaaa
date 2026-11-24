# A teacher's own lessons: today's timetable with live counts, a lesson's roster, and status corrections
class TeachingController < Controller
  # GET /api/teacher/today?date=YYYY-MM-DD
  def today
    return halt_error(403, 'Hanya guru yang punya jadwal mengajar') unless scope.teacher?

    now = Time.now
    date = date_param('date', now.to_date)
    return halt_error(422, 'Tanggal belum terjadi') if date > now.to_date

    lessons = Schedule.live.where(teacher_id: scope.teacher_id).eager(:subject, :room, :study_group)
                      .order(:start_time).all.select { |s| s.on?(date) }
    periods = Schedule.periods_on(lessons.map(&:study_group_id).uniq, date)
    rows = Attendance.where(schedule_id: lessons.map(&:id), attendance_date: date).select_map(%i[schedule_id student_id status])
    statuses = rows.group_by(&:first).transform_values { |list| list.to_h { |_, sid, st| [sid, st] } }
    enrolled = StudentEnrollment.active.where(study_group_id: lessons.map(&:study_group_id))
                                .select_map(%i[study_group_id student_id]).group_by(&:first)
                                .transform_values { |list| list.map(&:last) }

    json_response({
      date: date.iso8601,
      now: now.iso8601,
      lessons: lessons.map do |s|
        LessonSerializer.render(s, date: date, now: now, period: periods[s.id])
                        .merge(counts: LessonSerializer.counts(enrolled.fetch(s.study_group_id, []), statuses.fetch(s.id, {})))
      end
    })
  end

  # GET /api/teacher/schedules/:id/roster?date=YYYY-MM-DD
  def roster
    schedule = Schedule.live.eager(:subject, :room, :study_group, :teacher).where(id: params[:id]).first
    return halt_error(404, 'Jadwal tidak ditemukan') unless schedule
    return halt_error(403, 'Kamu bukan pengajar atau wali kelas ini') unless scope.manages_schedule?(schedule)

    now = Time.now
    date = date_param('date', now.to_date)
    return halt_error(422, 'Tanggal belum terjadi') if date > now.to_date
    return halt_error(422, 'Pelajaran ini tidak ada di tanggal itu') unless schedule.on?(date)

    students = schedule.study_group.students
    attendances = Attendance.where(schedule_id: schedule.id, attendance_date: date).all.to_h { |a| [a.student_id, a] }
    corrections = AttendanceCorrection.where(attendance_id: attendances.values.map(&:id)).eager(:corrector)
                                      .order(Sequel.desc(:created_at), Sequel.desc(:id)).all.group_by(&:attendance_id)
    statuses = attendances.transform_values(&:status)

    json_response({
      lesson: LessonSerializer.render(schedule, date: date, now: now,
                                                period: Schedule.periods_on([schedule.study_group_id], date)[schedule.id])
                              .merge(counts: LessonSerializer.counts(students.map(&:id), statuses)),
      now: now.iso8601,
      students: students.map do |student|
        a = attendances[student.id]
        {
          id: student.id,
          nis: student.local_student_id,
          name: student.name,
          attendance: a && {
            id: a.id,
            status: a.status,
            check_in_time: a.check_in_time&.iso8601,
            notes: a.status_notes,
            request_attendance_id: a.request_attendance_id
          },
          corrections: (a ? corrections.fetch(a.id, []) : []).map { |c| CorrectionSerializer.render(c) }
        }
      end
    })
  end

  # PUT /api/teacher/attendances  { schedule_id, student_id, date, status, reason }
  def correct
    return halt_error(403, 'Hanya guru yang bisa mengubah status') unless scope.teacher?

    render_result(CorrectAttendanceService.call(scope: scope, params: parse_json)) do |value|
      a = value[:attendance]
      {
        attendance: { id: a.id, status: a.status, check_in_time: a.check_in_time&.iso8601, notes: a.status_notes,
                      request_attendance_id: a.request_attendance_id },
        correction: CorrectionSerializer.render(value[:correction])
      }
    end
  end
end
