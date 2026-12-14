require 'date'

module Teaching
  # A teacher changes one student's status for one lesson on one date.
  # The reason is required, and every change appends an AttendanceCorrection row.
  class CorrectAttendanceService < Service
    include Concerns::Attributes

    # TECH DEBT(configs): statuses and the reason length limit belong in the
    # configs table.
    STATUSES = %w[present late excused sick absent].freeze
    MAX_REASON = 500

    def initialize(user:, params:, now: Time.now)
      @user = user
      @params = params.is_a?(Hash) ? params : {}
      @now = now
    end

    private

    def perform
      scope = Helpers::AccessScope.new(@user)
      return failure('teacher_profile_not_found', status: 403) unless scope.teacher?

      status = attr_str(@params, 'status')
      return failure('invalid_status', status: 422) unless STATUSES.include?(status)

      reason = attr_str(@params, 'reason')
      return failure('reason_required', status: 422) if reason.empty?
      return failure('reason_too_long', status: 422) if reason.length > MAX_REASON

      date = requested_date
      return failure('invalid_date', status: 422) unless date
      return failure('future_date', status: 422) if date > @now.to_date

      schedule = Schedule.active.where(id: parse_integer_id(fetch_attr(@params, 'schedule_id'))).first
      return failure('schedule_not_found', status: 404) unless schedule
      return failure('forbidden', status: 403) unless scope.manages_schedule?(schedule)
      return failure('lesson_not_on_date', status: 422) unless schedule.on?(date)

      student_id = parse_integer_id(fetch_attr(@params, 'student_id'))
      return failure('student_not_enrolled', status: 422) unless enrolled?(schedule, student_id)

      change(scope, schedule, student_id, date, status, reason)
    rescue Sequel::UniqueConstraintViolation
      failure('attendance_conflict', status: 409)
    end

    def change(scope, schedule, student_id, date, status, reason)
      result = nil

      DB.transaction do
        attendance = Attendance.active
                               .where(student_id: student_id, schedule_id: schedule.id, attendance_date: date)
                               .for_update
                               .first
        from_status = attendance&.status

        if from_status == status
          result = failure('status_unchanged', status: 422)
        else
          attendance ||= Attendance.new(student_id: student_id, schedule_id: schedule.id, attendance_date: date)
          attendance.update(status: status, status_notes: reason)

          correction = AttendanceCorrection.create(
            attendance_id: attendance.id,
            from_status: from_status,
            to_status: status,
            reason: reason,
            corrected_by: scope.user.id,
            created_at: @now
          )

          result = success({ attendance: attendance, correction: correction }, status: 200)
        end
      end

      if result.success?
        student_user_id = Student.where(id: student_id).get(:user_id)
        corr = result.data[:correction]
        if student_user_id
          Helpers::CommsEventEmitter.emit('attendance.corrected', {
            student_user_id: student_user_id,
            schedule_id: schedule.id,
            date: date.iso8601,
            from_status: corr.from_status.to_s,
            to_status: status,
            reason: reason,
            corrected_by_user_id: scope.user.id,
            corrected_by_name: scope.user.name
          })
        end
      end

      result
    end

    def enrolled?(schedule, student_id)
      return false unless student_id

      StudentEnrollment.active
                       .where(study_group_id: schedule.study_group_id, student_id: student_id)
                       .any?
    end

    def requested_date
      raw = fetch_attr(@params, 'date').to_s.strip
      return @now.to_date if raw.empty?

      parse_date(raw)
    end
  end
end
