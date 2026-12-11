module Subjects
  # Shared input parsing for subject writes.
  module Attributes
    private

    def subject_attributes(body)
      name = body['name']
      return [nil, failure('subject_name_required', status: 422)] unless name.is_a?(String)

      name = name.strip
      return [nil, failure('subject_name_required', status: 422)] if name.empty?

      grade = parse_integer_id(body['grade_level'])
      return [nil, failure('invalid_grade_level', status: 422)] unless (1..12).cover?(grade)

      [{ name: name, grade_level: grade }, nil]
    end
  end
end
