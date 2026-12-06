module Attendances
  # The logged-in student's own excused/sick requests, newest first.
  class RequestListService < Service
    def initialize(user:)
      @user = user
    end

    private

    def perform
      student = @user.student
      return failure('student_profile_not_found', status: 403) unless student

      requests = RequestAttendance.active
                                   .where(student_id: student.id)
                                   .eager(:closed_by_user)
                                   .order(Sequel.desc(:created_at), Sequel.desc(:id))
                                   .all

      success(requests)
    end
  end
end
