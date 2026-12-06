module Schedules
  # The student's weekly lessons with a per-lesson attendance tally.
  class ListService < Service
    def initialize(user:)
      @user = user
    end

    private

    def perform
      student = @user.student
      return failure('student_profile_not_found', status: 403) unless student

      group = student.current_study_group
      return success([], status: 200) unless group

      schedules = Schedule.active
                          .where(study_group_id: group.id)
                          .eager(:subject, :room, :teacher)
                          .all
                          .sort_by { |schedule| [schedule.day_of_week % 7, schedule.start_time.strftime('%H:%M')] }

      records = Attendance.active
                          .where(student_id: student.id, schedule_id: schedules.map(&:id))
                          .all
                          .group_by(&:schedule_id)

      items = schedules.map do |schedule|
        {
          schedule: schedule,
          stats: AttendanceStats.new(records.fetch(schedule.id, []))
        }
      end

      success(items, status: 200)
    end
  end
end
