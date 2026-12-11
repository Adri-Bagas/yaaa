require 'date'

module Teaching
  # One lesson's enrolled students on one date, with their rows and correction trail.
  class RosterService < Service
    include Concerns::Attributes

    def initialize(user:, schedule_id:, date: nil, now: Time.now)
      @user = user
      @schedule_id = schedule_id
      @date = date
      @now = now
    end

    private

    def perform
      scope = Helpers::AccessScope.new(@user)
      return failure('teacher_profile_not_found', status: 403) unless scope.teacher?

      schedule = Schedule.active
                         .eager(:subject, :room, :study_group, :teacher)
                         .where(id: @schedule_id)
                         .first
      return failure('schedule_not_found', status: 404) unless schedule
      return failure('forbidden', status: 403) unless scope.manages_schedule?(schedule)

      date = requested_date
      return failure('invalid_date', status: 422) unless date
      return failure('future_date', status: 422) if date > @now.to_date
      return failure('lesson_not_on_date', status: 422) unless schedule.on?(date)

      students = StudentEnrollment.active
                                  .where(study_group_id: schedule.study_group_id)
                                  .eager(:student)
                                  .all
                                  .map(&:student)
                                  .compact
                                  .sort_by(&:name)

      attendances = Attendance.active
                              .where(schedule_id: schedule.id, attendance_date: date)
                              .all
                              .each_with_object({}) { |attendance, index| index[attendance.student_id] = attendance }
      corrections = AttendanceCorrection.where(attendance_id: attendances.values.map(&:id))
                                        .eager(:corrector)
                                        .order(Sequel.desc(:created_at), Sequel.desc(:id))
                                        .all
                                        .group_by(&:attendance_id)

      lesson = {
        schedule: schedule,
        date: date,
        now: @now,
        period: period_for(schedule, date),
        counts: AttendanceCounts.for(
          student_ids: students.map(&:id),
          statuses: attendances.transform_values(&:status)
        )
      }

      success({
        lesson: lesson,
        now: @now,
        students: students.map { |student| student_row(student, attendances, corrections) }
      })
    end

    def student_row(student, attendances, corrections)
      attendance = attendances[student.id]

      {
        id: student.id,
        nis: student.local_student_id,
        name: student.name,
        attendance: attendance && {
          id: attendance.id,
          status: attendance.status,
          check_in_time: attendance.check_in_time&.iso8601,
          notes: attendance.status_notes,
          request_attendance_id: attendance.request_attendance_id
        },
        corrections: attendance ? corrections.fetch(attendance.id, []) : []
      }
    end

    # Numbered inside the group's whole day, not just this one lesson.
    def period_for(schedule, date)
      lessons = Schedule.active.where(study_group_id: schedule.study_group_id).all
      Schedule.periods_on(lessons, date)[schedule.id]
    end

    def requested_date
      raw = @date.to_s.strip
      return @now.to_date if raw.empty?

      parse_date(raw)
    end
  end
end
