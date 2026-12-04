module Admin
  # Updates a study group's name, grade_level, and homeroom_teacher_id.
  class UpdateStudyGroupService < Service
    include StudyGroupValidation

    def initialize(
      id:,
      attributes:,
      study_group_model: StudyGroup,
      teacher_model: Teacher,
      serializer: Admin::StudyGroupSerializer
    )
      @id                = id
      @attributes        = attributes.is_a?(Hash) ? attributes : {}
      @study_group_model = study_group_model
      @teacher_model     = teacher_model
      @serializer        = serializer
    end

    private

    def perform
      group = @study_group_model.active.where(id: @id).first
      return failure('study_group_not_found', status: 404) unless group

      if attr_present?(@attributes, 'academic_year_id')
        posted_year_id = parse_integer_id(fetch_attr(@attributes, 'academic_year_id'))
        return failure('academic_year_fixed', status: 422) if posted_year_id != group.academic_year_id
      end

      attrs, error = validate_common_attributes(@attributes, teacher_model: @teacher_model)
      return error if error

      duplicate = @study_group_model.where(name: attrs[:name], academic_year_id: group.academic_year_id)
                                    .exclude(id: group.id)
                                    .any?
      return failure('study_group_name_taken', status: 409) if duplicate

      group.update(
        name: attrs[:name],
        grade_level: attrs[:grade_level],
        homeroom_teacher_id: attrs[:homeroom_teacher_id]
      )
      success(@serializer.render_as_hash(group), status: 200)
    rescue Sequel::UniqueConstraintViolation
      failure('study_group_name_taken', status: 409)
    end
  end
end
