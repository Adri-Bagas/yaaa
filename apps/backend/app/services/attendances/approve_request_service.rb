module Attendances
  # Approves an excused/sick request and writes the requested status onto every
  # lesson of the student's group inside the requested dates.
  #
  # A missing row is inserted, an auto-marked `absent` row is overwritten and
  # logged as a correction, and a real check-in is left alone.
  class ApproveRequestService < Service
    def initialize(user:, request_id:, now: Time.now)
      @user = user
      @request_id = request_id
      @now = now
    end

    private

    def perform
      scope = Helpers::AccessScope.new(@user)
      return failure('teacher_profile_not_found', status: 403) unless scope.teacher?

      result = nil

      DB.transaction do
        request = RequestAttendance.active
                                   .where(id: @request_id)
                                   .eager(:student)
                                   .for_update
                                   .first
        result = review(scope, request)
      end

      if result.success?
        req = result.data[:request]
        Helpers::CommsEventEmitter.emit('request.closed', {
          request_id: req.id,
          outcome: 'accepted',
          closed_by_user_id: scope.user.id,
          closed_by_name: scope.user.name,
          written: result.data[:written],
          kept: result.data[:kept]
        })
      end

      result
    end

    def review(scope, request)
      return failure('request_not_found', status: 404) unless request

      group_id = StudentEnrollment.active_group_id(request.student_id)
      return failure('forbidden', status: 403) unless scope.reviews_group?(group_id)
      return failure('request_already_processed', status: 409) unless request.request_status == 'on_review'

      write_attendance(scope, request, group_id)
    end

    def write_attendance(scope, request, group_id)
      schedules = Schedule.active.where(study_group_id: group_id).all
      lessons = request.dates.flat_map do |date|
        schedules.select { |schedule| schedule.on?(date) }.map { |schedule| [schedule.id, date] }
      end

      attendances = Attendance.active
                              .where(
                                student_id: request.student_id,
                                schedule_id: schedules.map(&:id),
                                attendance_date: request.dates
                              )
                              .all
      by_lesson = attendances.to_h { |attendance| [[attendance.schedule_id, attendance.attendance_date], attendance] }
      plan = RequestReviewPlan.for(
        lessons: lessons,
        existing: by_lesson.transform_values(&:status)
      )

      written = insert_missing(plan[:insert], request) + overwrite_absent(plan[:overwrite], by_lesson, request, scope)
      request.update(
        request_status: 'accepted',
        closed_by: scope.user.id,
        closed_at: @now
      )
      request.associations[:closed_by_user] = scope.user

      success({
        request: request,
        study_group: StudyGroup[group_id]&.name,
        written: written,
        kept: plan[:keep].size
      })
    end

    def insert_missing(lessons, request)
      lessons.count do |schedule_id, date|
        Attendance.dataset.insert_conflict.insert(
          student_id: request.student_id,
          schedule_id: schedule_id,
          attendance_date: date,
          status: request.status,
          status_notes: note_for(request),
          request_attendance_id: request.id
        )
      end
    end

    def overwrite_absent(lessons, by_lesson, request, scope)
      lessons.count do |key|
        attendance = by_lesson.fetch(key)
        attendance.update(
          status: request.status,
          status_notes: note_for(request),
          request_attendance_id: request.id
        )
        AttendanceCorrection.create(
          attendance_id: attendance.id,
          from_status: 'absent',
          to_status: request.status,
          reason: "#{note_for(request)}: #{request.request_reason}",
          corrected_by: scope.user.id,
          request_attendance_id: request.id,
          created_at: @now
        )
      end
    end

    def note_for(request)
      request.status == 'sick' ? 'Pengajuan sakit disetujui' : 'Pengajuan izin disetujui'
    end
  end
end
