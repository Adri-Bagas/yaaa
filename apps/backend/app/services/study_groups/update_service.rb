module StudyGroups
  # Updates a study group's name, grade_level, and homeroom_teacher_id.
  class UpdateService < Service
    include Validation

    def initialize(id:, attributes:)
      @id         = id
      @attributes = attributes.is_a?(Hash) ? attributes : {}
    end

    private

    def perform
      group = StudyGroup.active.where(id: @id).first
      return failure('study_group_not_found', status: 404) unless group

      if attr_present?(@attributes, 'academic_year_id')
        posted_year_id = parse_integer_id(fetch_attr(@attributes, 'academic_year_id'))
        return failure('academic_year_fixed', status: 422) if posted_year_id != group.academic_year_id
      end

      attrs, error = validate_common_attributes(@attributes)
      return error if error

      duplicate = StudyGroup.where(name: attrs[:name], academic_year_id: group.academic_year_id)
                            .exclude(id: group.id)
                            .any?
      return failure('study_group_name_taken', status: 409) if duplicate

      group.update(
        name: attrs[:name],
        grade_level: attrs[:grade_level],
        homeroom_teacher_id: attrs[:homeroom_teacher_id]
      )
      Helpers::CommsEventEmitter.emit('directory.changed', { kind: 'study_group', id: group.id })
      success(StudyGroupSerializer.render_as_hash(group), status: 200)
    rescue Sequel::UniqueConstraintViolation
      failure('study_group_name_taken', status: 409)
    end
  end
end
