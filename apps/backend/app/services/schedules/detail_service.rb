module Schedules
  # One lesson with the same tally as the weekly list, plus recent meetings.
  class DetailService < Service
    # TECH DEBT(configs): the recent-attendance limit belongs in the configs
    # table.
    RECENT_LIMIT = 3

    def initialize(user:, schedule_id:)
      @user = user
      @schedule_id = schedule_id
    end

    private

    def perform
      student = @user.student
      return failure("student_profile_not_found", status: 403) unless student

      group = student.current_study_group
      return failure("schedule_not_found", status: 404) unless group

      schedule = Schedule.active
                         .where(id: @schedule_id, study_group_id: group.id)
                         .eager(:subject, :room, :teacher)
                         .first
      return failure("schedule_not_found", status: 404) unless schedule

      records = Attendance.active
                          .where(student_id: student.id, schedule_id: schedule.id)
                          .order(Sequel.desc(:attendance_date), Sequel.desc(:id))
                          .all

      recent = records.first(RECENT_LIMIT)
      recent.each { |record| record.associations[:schedule] = schedule }

      success({
                summary: { schedule: schedule, stats: AttendanceStats.new(records) },
                recent: recent
              }, status: 200)
    end
  end
end
