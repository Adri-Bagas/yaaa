module Attendances
  # Rejects an excused/sick request with a reason the student can read.
  class RejectRequestService < Service
    MAX_REASON = 500

    def initialize(user:, request_id:, reason:, now: Time.now)
      @user = user
      @request_id = request_id
      @reason = reason
      @now = now
    end

    private

    def perform
      scope = Helpers::AccessScope.new(@user)
      return failure('teacher_profile_not_found', status: 403) unless scope.teacher?

      reason = @reason.to_s.strip
      return failure('reason_required', status: 422) if reason.empty?
      return failure('reason_too_long', status: 422) if reason.length > MAX_REASON

      result = nil

      DB.transaction do
        request = RequestAttendance.active
                                   .where(id: @request_id)
                                   .eager(:student)
                                   .for_update
                                   .first
        result = reject(scope, request, reason)
      end

      if result.success?
        req = result.data[:request]
        Helpers::CommsEventEmitter.emit('request.closed', {
          request_id: req.id,
          outcome: 'rejected',
          closed_by_user_id: scope.user.id,
          closed_by_name: scope.user.name,
          reason: reason
        })
      end

      result
    end

    def reject(scope, request, reason)
      return failure('request_not_found', status: 404) unless request

      group_id = StudentEnrollment.active_group_id(request.student_id)
      return failure('forbidden', status: 403) unless scope.reviews_group?(group_id)
      return failure('request_already_processed', status: 409) unless request.request_status == 'on_review'

      request.update(
        request_status: 'rejected',
        reject_reason: reason,
        closed_by: scope.user.id,
        closed_at: @now
      )
      request.associations[:closed_by_user] = scope.user

      success({
        request: request,
        study_group: StudyGroup[group_id]&.name
      })
    end
  end
end
