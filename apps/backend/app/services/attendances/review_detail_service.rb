module Attendances
  # One request the caller is allowed to review.
  class ReviewDetailService < Service
    def initialize(user:, request_id:)
      @user = user
      @request_id = request_id
    end

    private

    def perform
      scope = Helpers::AccessScope.new(@user)
      return failure('teacher_profile_not_found', status: 403) unless scope.teacher?

      request = RequestAttendance.active
                                 .where(id: @request_id)
                                 .eager(:student, :closed_by_user)
                                 .first
      return failure('request_not_found', status: 404) unless request

      group_id = StudentEnrollment.active_group_id(request.student_id)
      return failure('forbidden', status: 403) unless scope.reviews_group?(group_id)

      success({
        request: request,
        study_group: group_id && StudyGroup[group_id]&.name
      })
    end
  end
end
