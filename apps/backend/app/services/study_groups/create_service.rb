module StudyGroups
  # Creates a study group inside an existing academic year.
  class CreateService < Service
    include Validation

    def initialize(attributes:)
      @attributes = attributes.is_a?(Hash) ? attributes : {}
    end

    private

    def perform
      attrs, error = validate_common_attributes(@attributes)
      return error if error

      academic_year_id = parse_integer_id(fetch_attr(@attributes, 'academic_year_id'))
      academic_year = academic_year_id && AcademicYear.where(id: academic_year_id).first
      return failure('academic_year_not_found', status: 422) unless academic_year

      if StudyGroup.where(name: attrs[:name], academic_year_id: academic_year.id).any?
        return failure('study_group_name_taken', status: 409)
      end

      group = StudyGroup.create(
        name: attrs[:name],
        grade_level: attrs[:grade_level],
        academic_year_id: academic_year.id,
        homeroom_teacher_id: attrs[:homeroom_teacher_id]
      )
      Helpers::CommsEventEmitter.emit('directory.changed', { kind: 'study_group', id: group.id })
      success(StudyGroupSerializer.render_as_hash(group), status: 201)
    rescue Sequel::UniqueConstraintViolation
      failure('study_group_name_taken', status: 409)
    end
  end
end
