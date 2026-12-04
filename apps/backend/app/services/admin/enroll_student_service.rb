module Admin
  # Enrolls a student into a study group or moves their existing enrollment for that academic year.
  class EnrollStudentService < Service
    def initialize(
      attributes:,
      student_model: Student,
      study_group_model: StudyGroup,
      enrollment_model: StudentEnrollment,
      db: DB
    )
      @attributes        = attributes.is_a?(Hash) ? attributes : {}
      @student_model     = student_model
      @study_group_model = study_group_model
      @enrollment_model  = enrollment_model
      @db                = db
    end

    private

    def perform
      student_id = parse_integer_id(fetch_attr('student_id'))
      student = student_id && @student_model.active.where(id: student_id).first
      return failure('student_not_found', status: 404) unless student

      study_group_id = parse_integer_id(fetch_attr('study_group_id'))
      study_group = study_group_id && @study_group_model.active.where(id: study_group_id).first
      return failure('study_group_not_found', status: 404) unless study_group

      enrollment = nil
      status = nil

      @db.transaction do
        enrollment = @enrollment_model.where(
          student_id: student.id,
          academic_year_id: study_group.academic_year_id
        ).first

        if enrollment
          enrollment.update(
            study_group_id: study_group.id,
            status: 'active',
            deleted_at: nil
          )
          status = 200
        else
          enrollment = @enrollment_model.create(
            student_id: student.id,
            study_group_id: study_group.id,
            academic_year_id: study_group.academic_year_id,
            status: 'active'
          )
          status = 201
        end
      end

      success(
        {
          enrollment_id: enrollment.id,
          student_id: enrollment.student_id,
          study_group_id: enrollment.study_group_id
        },
        status: status
      )
    end

    def fetch_attr(key)
      @attributes.key?(key) ? @attributes[key] : @attributes[key.to_sym]
    end

    def parse_integer_id(value)
      return nil if value.nil? || value == true || value == false
      return value if value.is_a?(Integer)
      return nil unless value.is_a?(String) && value.strip.match?(/\A\d+\z/)

      value.strip.to_i
    end
  end
end
