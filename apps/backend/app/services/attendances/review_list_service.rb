module Attendances
  # Excused/sick requests from students in the groups the caller teaches or is
  # wali of, split into the on-review queue and the closed history.
  class ReviewListService < Service
    CLOSED_LIMIT = 100

    def initialize(user:, status: nil)
      @user = user
      @status = status.to_s
    end

    private

    def perform
      scope = Helpers::AccessScope.new(@user)
      return failure('teacher_profile_not_found', status: 403) unless scope.teacher?

      group_names = visible_group_names(scope)
      requests = RequestAttendance.active
                                  .where(student_id: group_names.keys, request_status: statuses)
                                  .eager(:student, :closed_by_user)

      requests = if closed?
                   requests.order(Sequel.desc(:closed_at), Sequel.desc(:id)).limit(CLOSED_LIMIT)
                 else
                   requests.order(:created_at, :id)
                 end

      success({ requests: requests.all, group_names: group_names })
    end

    def closed?
      @status == 'closed'
    end

    def statuses
      closed? ? %w[accepted rejected] : %w[on_review]
    end

    def visible_group_names(scope)
      return {} if scope.visible_group_ids.empty?

      StudentEnrollment.active
                       .where(study_group_id: scope.visible_group_ids)
                       .eager(:study_group)
                       .all
                       .each_with_object({}) do |enrollment, names|
        names[enrollment.student_id] ||= enrollment.study_group&.name
      end
    end
  end
end
