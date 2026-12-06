module Attendances
  # The student's own attendance history, newest first.
  class HistoryService < Service
    def initialize(user:)
      @user = user
    end

    private

    def perform
      student = @user.student
      return failure("student_profile_not_found", status: 403) unless student

      records = Attendance.active
                          .where(student_id: student.id)
                          .eager(schedule: :subject)
                          .order(Sequel.desc(:attendance_date), Sequel.desc(:id))
                          .all

      success(records, status: 200)
    end
  end
end
