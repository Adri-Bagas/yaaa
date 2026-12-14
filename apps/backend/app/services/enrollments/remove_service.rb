module Enrollments
  # Soft-deletes a student enrollment by setting deleted_at.
  class RemoveService < Service
    def initialize(id:)
      @id = id
    end

    private

    def perform
      enrollment = StudentEnrollment.where(id: @id, deleted_at: nil).first
      return failure('enrollment_not_found', status: 404) unless enrollment

      enrollment.update(deleted_at: Time.now.utc)
      Helpers::CommsEventEmitter.emit('directory.changed', { kind: 'enrollment', id: enrollment.id })
      success(nil, status: 204)
    end
  end
end
