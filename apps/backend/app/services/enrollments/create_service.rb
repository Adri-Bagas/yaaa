module Enrollments
  # Creates a new student enrollment in a study group for that group's academic year.
  class CreateService < Service
    include Lookup

    def initialize(
      attributes:,
      student_model: Student,
      study_group_model: StudyGroup,
      enrollment_model: StudentEnrollment
    )
      @attributes        = attributes.is_a?(Hash) ? attributes : {}
      @student_model     = student_model
      @study_group_model = study_group_model
      @enrollment_model  = enrollment_model
    end

    private

    def perform
      student, study_group, error = resolve_student_and_group(
        @attributes,
        student_model: @student_model,
        study_group_model: @study_group_model
      )
      return error if error

      existing = @enrollment_model.where(
        student_id: student.id,
        academic_year_id: study_group.academic_year_id
      ).first
      return failure('enrollment_already_exists', status: 409) if existing

      enrollment = @enrollment_model.create(
        student_id: student.id,
        study_group_id: study_group.id,
        academic_year_id: study_group.academic_year_id,
        status: 'active'
      )

      success(enrollment_payload(enrollment), status: 201)
    rescue Sequel::UniqueConstraintViolation
      failure('enrollment_already_exists', status: 409)
    end
  end
end
