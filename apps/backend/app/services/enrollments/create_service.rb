module Enrollments
  # Enrolls a student in a study group for that group's academic year.
  class CreateService < Service
    include Lookup

    # Returned when the student is already enrolled in the same academic year;
    # the controller routes those requests to UpdateService instead.
    DUPLICATE_ERROR = 'enrollment_already_exists'.freeze

    def initialize(attributes:)
      @attributes = attributes.is_a?(Hash) ? attributes : {}
    end

    private

    def perform
      student, study_group, error = resolve_student_and_group(@attributes)
      return error if error
      return failure(DUPLICATE_ERROR, status: 409) if enrolled_in_year?(student, study_group)

      enrollment = StudentEnrollment.create(
        student_id: student.id,
        study_group_id: study_group.id,
        academic_year_id: study_group.academic_year_id,
        status: 'active'
      )

      Helpers::CommsEventEmitter.emit('directory.changed', { kind: 'enrollment', id: enrollment.id })
      success(enrollment_payload(enrollment), status: 201)
    rescue Sequel::UniqueConstraintViolation
      failure(DUPLICATE_ERROR, status: 409)
    end

    def enrolled_in_year?(student, study_group)
      !StudentEnrollment.where(
        student_id: student.id,
        academic_year_id: study_group.academic_year_id
      ).first.nil?
    end
  end
end
