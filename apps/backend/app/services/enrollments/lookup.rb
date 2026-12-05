module Enrollments
  # Shared lookup and payload formatting for enrollment services.
  module Lookup
    private

    def resolve_student_and_group(attributes, student_model:, study_group_model:)
      student_id = parse_integer_id(fetch_attr(attributes, 'student_id'))
      student = student_id && student_model.active.where(id: student_id).first
      return [nil, nil, failure('student_not_found', status: 404)] unless student

      study_group_id = parse_integer_id(fetch_attr(attributes, 'study_group_id'))
      study_group = study_group_id && study_group_model.active.where(id: study_group_id).first
      return [nil, nil, failure('study_group_not_found', status: 404)] unless study_group

      [student, study_group, nil]
    end

    def enrollment_payload(enrollment)
      {
        enrollment_id: enrollment.id,
        student_id: enrollment.student_id,
        study_group_id: enrollment.study_group_id
      }
    end

    def fetch_attr(attributes, key)
      attributes.key?(key) ? attributes[key] : attributes[key.to_sym]
    end

    def parse_integer_id(value)
      return nil if value.nil? || value == true || value == false
      return value if value.is_a?(Integer)
      return nil unless value.is_a?(String) && value.strip.match?(/\A\d+\z/)

      value.strip.to_i
    end
  end
end
