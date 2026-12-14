module Enrollments
  # Moves or reactivates an existing student enrollment within the same academic year.
  class UpdateService < Service
    include Lookup

    def initialize(attributes:, id: nil)
      @attributes = attributes.is_a?(Hash) ? attributes : {}
      @id         = id
    end

    private

    def perform
      student, study_group, error = resolve_student_and_group(@attributes)
      return error if error

      enrollment = find_enrollment(student, study_group)
      return failure('enrollment_not_found', status: 404) unless enrollment

      enrollment.update(
        study_group_id: study_group.id,
        status: 'active',
        deleted_at: nil
      )

      Helpers::CommsEventEmitter.emit('directory.changed', { kind: 'enrollment', id: enrollment.id })
      success(enrollment_payload(enrollment), status: 200)
    end

    def find_enrollment(student, study_group)
      if @id
        StudentEnrollment.where(id: @id).first
      else
        StudentEnrollment.where(
          student_id: student.id,
          academic_year_id: study_group.academic_year_id
        ).first
      end
    end
  end
end
