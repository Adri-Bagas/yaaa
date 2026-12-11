module Subjects
  # Soft-deletes a subject. The row lock keeps a schedule from being created
  # for the subject between the in-use check and the delete.
  class RemoveService < Service
    def initialize(id:)
      @id = id
    end

    private

    def perform
      result = nil

      DB.transaction do
        subject = Subject.active.for_update.first(id: @id)
        if subject.nil?
          result = failure('subject_not_found', status: 404)
        elsif Schedule.active.where(subject_id: subject.id).any?
          result = failure('subject_in_use', status: 409)
        else
          subject.update(deleted_at: Time.now)
          result = success(status: 204)
        end
      end

      result
    end
  end
end
