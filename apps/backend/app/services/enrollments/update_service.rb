module Enrollments
  # Moves or reactivates an existing student enrollment within the same academic year.
  class UpdateService < Service
    include Lookup

    def initialize(
      attributes:,
      id: nil,
      student_model: Student,
      study_group_model: StudyGroup,
      enrollment_model: StudentEnrollment
    )
      @attributes        = attributes.is_a?(Hash) ? attributes : {}
      @id                = id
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

      enrollment = find_enrollment(student, study_group)
      return failure('enrollment_not_found', status: 404) unless enrollment

      enrollment.update(
        study_group_id: study_group.id,
        status: 'active',
        deleted_at: nil
      )

      success(enrollment_payload(enrollment), status: 200)
    end

    def find_enrollment(student, study_group)
      if @id
        @enrollment_model.where(id: @id).first
      else
        @enrollment_model.where(
          student_id: student.id,
          academic_year_id: study_group.academic_year_id
        ).first
      end
    end
  end
end
