module Schedules
  # Today's lessons for the logged-in student, with the live window state.
  class TodayService < Service
    def initialize(user:, now: Time.now)
      @user = user
      @now = now
    end

    private

    def perform
      student = @user.student
      return failure('student_profile_not_found', status: 403) unless student

      group = student.current_study_group
      return success([], status: 200) unless group

      date = @now.to_date
      schedules = Schedule.active
                          .where(study_group_id: group.id, day_of_week: stored_days(date))
                          .eager(:subject, :room)
                          .order(:start_time)
                          .all

      attendances = Attendance.active
                              .where(student_id: student.id,
                                     attendance_date: date,
                                     schedule_id: schedules.map(&:id))
                              .all
                              .each_with_object({}) do |attendance, index|
                                index[attendance.schedule_id] = attendance
                              end

      items = schedules.map do |schedule|
        attendance = attendances[schedule.id]
        attendance.associations[:schedule] = schedule if attendance

        {
          schedule: schedule,
          window: AttendanceWindow.for(
            date: date,
            start_time: schedule.start_time,
            end_time: schedule.end_time,
            now: @now
          ),
          attendance: attendance,
          needs_location: location?(schedule.room)
        }
      end

      success(items, status: 200)
    end

    # Stored form is 1..7 (Monday..Sunday). Accept 0 for Sunday too, because
    # the API contract uses the JavaScript form at the edge.
    def stored_days(date)
      [date.cwday, date.cwday % 7].uniq
    end

    def location?(room)
      longitude, latitude = Helpers::RoomGeoCache.parse_point(room&.location)
      !longitude.nil? && !latitude.nil?
    end
  end
end
