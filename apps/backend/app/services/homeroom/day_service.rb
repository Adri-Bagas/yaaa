require 'date'

module Homeroom
  # One group's lessons and every student's status per lesson on a date.
  class DayService < Service
    include Concerns::Attributes

    def initialize(user:, group_id:, date:)
      @user = user
      @group_id = group_id
      @date = date
    end

    private

    def perform
      group = find_group
      return group if group.is_a?(Service::Result)

      date = parse_date(@date.to_s)
      return failure('invalid_date', status: 422) unless date

      success({
        date: date.iso8601,
        group: { id: group.id, name: group.name },
        **grid_data(group, date)
      })
    end

    def find_group
      group = StudyGroup.active.where(id: @group_id).first
      return failure('group_not_found', status: 404) unless group

      scope = Helpers::AccessScope.new(@user)
      return failure('forbidden', status: 403) unless scope.homeroom_of?(group)

      group
    end

    def grid_data(group, date)
      lessons = Schedule.active
                        .where(study_group_id: group.id)
                        .eager(:subject, :teacher)
                        .order(:start_time)
                        .all
                        .select { |schedule| schedule.on?(date) }
      students = StudentEnrollment.active
                                  .where(study_group_id: group.id)
                                  .eager(:student)
                                  .all
                                  .map(&:student)
                                  .compact
                                  .sort_by(&:name)
      attendances = Attendance.active
                              .where(schedule_id: lessons.map(&:id), attendance_date: date)
                              .all
                              .group_by(&:student_id)
      periods = Schedule.periods_on(lessons, date)

      {
        lessons: lessons.map { |schedule| lesson_row(schedule, periods) },
        students: students.map { |student| student_row(student, attendances.fetch(student.id, [])) }
      }
    end

    def lesson_row(schedule, periods)
      {
        id: schedule.id,
        subject: schedule.subject&.name,
        teacher: schedule.teacher&.name,
        start_time: schedule.start_time.strftime('%H:%M'),
        end_time: schedule.end_time.strftime('%H:%M'),
        period: periods[schedule.id]
      }
    end

    def student_row(student, attendances)
      {
        id: student.id,
        nis: student.local_student_id,
        name: student.name,
        statuses: attendances.to_h { |attendance| [attendance.schedule_id, attendance.status] }
      }
    end
  end
end
