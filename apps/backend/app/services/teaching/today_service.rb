require 'date'

module Teaching
  # The caller's own lessons on one date, with the live window and counts.
  class TodayService < Service
    include Concerns::Attributes

    def initialize(user:, date: nil, now: Time.now)
      @user = user
      @date = date
      @now = now
    end

    private

    def perform
      scope = Helpers::AccessScope.new(@user)
      return failure('teacher_profile_not_found', status: 403) unless scope.teacher?

      date = requested_date
      return failure('invalid_date', status: 422) unless date
      return failure('future_date', status: 422) if date > @now.to_date

      schedules = Schedule.active
                          .where(teacher_id: scope.teacher.id)
                          .eager(:subject, :room, :study_group, :teacher)
                          .order(:start_time)
                          .all
                          .select { |schedule| schedule.on?(date) }

      periods = periods_for(schedules, date)
      attendances = Attendance.active
                              .where(schedule_id: schedules.map(&:id), attendance_date: date)
                              .all
                              .group_by(&:schedule_id)
      enrollments = StudentEnrollment.active
                                     .where(study_group_id: schedules.map(&:study_group_id).uniq)
                                     .all
                                     .group_by(&:study_group_id)

      lessons = schedules.map do |schedule|
        student_ids = enrollments.fetch(schedule.study_group_id, []).map(&:student_id)
        statuses = attendances.fetch(schedule.id, []).to_h { |attendance| [attendance.student_id, attendance.status] }

        {
          schedule: schedule,
          date: date,
          now: @now,
          period: periods[schedule.id],
          counts: AttendanceCounts.for(student_ids: student_ids, statuses: statuses)
        }
      end

      success({ date: date, now: @now, lessons: lessons })
    end

    # Periods are numbered inside the group's whole day, including lessons this
    # teacher does not teach, so the number matches the student app.
    def periods_for(schedules, date)
      group_ids = schedules.map(&:study_group_id).uniq
      return {} if group_ids.empty?

      Schedule.periods_on(Schedule.active.where(study_group_id: group_ids).all, date)
    end

    def requested_date
      raw = @date.to_s.strip
      return @now.to_date if raw.empty?

      parse_date(raw)
    end
  end
end
