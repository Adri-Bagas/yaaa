module Subjects
  # Creates a subject. Uniqueness is enforced by the partial unique index on
  # (name, grade_level), so a concurrent request cannot slip a duplicate in.
  class CreateService < Service
    include Concerns::Attributes
    include Attributes

    def initialize(attributes:)
      @attributes = attributes.is_a?(Hash) ? attributes : {}
    end

    private

    def perform
      attrs, error = subject_attributes(@attributes)
      return error if error

      subject = Subject.create(attrs)
      success(SubjectSerializer.render_as_hash(subject), status: 201)
    rescue Sequel::UniqueConstraintViolation
      failure('subject_already_exists', status: 409)
    end
  end
end
