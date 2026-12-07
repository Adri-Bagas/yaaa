module StudyGroups
  # Shared attribute validation for creating and updating study groups.
  module Validation
    include Concerns::Attributes

    private

    def parse_grade_level(value)
      return nil if value.nil? || value == true || value == false
      return value if value.is_a?(Integer) && StudyGroup::GRADE_RANGE.cover?(value)
      return nil unless value.is_a?(String) && value.strip.match?(/\A\d+\z/)

      parsed = value.strip.to_i
      StudyGroup::GRADE_RANGE.cover?(parsed) ? parsed : nil
    end

    def validate_common_attributes(attributes)
      name = attr_str(attributes, 'name')
      return [nil, failure('name_required', status: 422)] if name.empty?

      grade_level = parse_grade_level(fetch_attr(attributes, 'grade_level'))
      return [nil, failure('invalid_grade_level', status: 422)] unless grade_level

      raw_teacher_id = fetch_attr(attributes, 'homeroom_teacher_id')
      homeroom_teacher_id = nil
      unless raw_teacher_id.nil? || (raw_teacher_id.is_a?(String) && raw_teacher_id.strip.empty?)
        homeroom_teacher_id = parse_integer_id(raw_teacher_id)
        teacher = homeroom_teacher_id && Teacher.active.where(id: homeroom_teacher_id).first
        return [nil, failure('homeroom_teacher_not_found', status: 422)] unless teacher
      end

      [{ name: name, grade_level: grade_level, homeroom_teacher_id: homeroom_teacher_id }, nil]
    end
  end
end
