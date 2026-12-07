module Enrollments
  # Shared lookup and payload formatting for enrollment services.
  module Lookup
    include Concerns::Attributes

    private

    def resolve_student_and_group(attributes)
      student_id = parse_integer_id(fetch_attr(attributes, 'student_id'))
      student = student_id && Student.active.where(id: student_id).first
      return [nil, nil, failure('student_not_found', status: 404)] unless student

      study_group_id = parse_integer_id(fetch_attr(attributes, 'study_group_id'))
      study_group = study_group_id && StudyGroup.active.where(id: study_group_id).first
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
  end
end
