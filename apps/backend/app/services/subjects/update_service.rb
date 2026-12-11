module Subjects
  # Updates a subject in place.
  class UpdateService < Service
    include Concerns::Attributes
    include Attributes

    def initialize(id:, attributes:)
      @id = id
      @attributes = attributes.is_a?(Hash) ? attributes : {}
    end

    private

    def perform
      subject = Subject.active.first(id: @id)
      return failure('subject_not_found', status: 404) unless subject

      attrs, error = subject_attributes(@attributes)
      return error if error

      subject.update(attrs)
      success(SubjectSerializer.render_as_hash(subject), status: 200)
    rescue Sequel::UniqueConstraintViolation
      failure('subject_already_exists', status: 409)
    end
  end
end
