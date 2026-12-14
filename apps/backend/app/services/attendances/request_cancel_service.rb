module Attendances
  # A student withdraws their own request while it is still waiting for review.
  # Accepted or rejected requests stay as they are.
  class RequestCancelService < Service
    def initialize(user:, request_id:, now: Time.now)
      @user = user
      @request_id = request_id
      @now = now
    end

    private

    def perform
      student = @user.student
      return failure('student_profile_not_found', status: 403) unless student

      result = nil

      DB.transaction do
        request = RequestAttendance.active
                                   .where(id: @request_id)
                                   .for_update
                                   .first
        result = cancel(request, student)
      end

      if result.success?
        Helpers::CommsEventEmitter.emit('request.closed', {
          request_id: result.data[:request].id,
          outcome: 'cancelled'
        })
      end

      result
    end

    def cancel(request, student)
      return failure('request_not_found', status: 404) unless request
      return failure('forbidden', status: 403) unless request.student_id == student.id
      return failure('request_already_processed', status: 409) unless request.request_status == 'on_review'

      # The student cancelled it, so there is no staff member to credit.
      request.update(request_status: 'cancelled', closed_at: @now)

      success({ request: request }, status: 200)
    end
  end
end
