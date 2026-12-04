module Admin
  # Soft-deletes a student enrollment by setting deleted_at.
  class RemoveEnrollmentService < Service
    def initialize(id:, enrollment_model: StudentEnrollment)
      @id               = id
      @enrollment_model = enrollment_model
    end

    private

    def perform
      enrollment = @enrollment_model.where(id: @id, deleted_at: nil).first
      return failure('enrollment_not_found', status: 404) unless enrollment

      enrollment.update(deleted_at: Time.now.utc)
      success(nil, status: 204)
    end
  end
end
