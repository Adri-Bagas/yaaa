module Admin
  # Creates a study group inside an existing academic year.
  class CreateStudyGroupService < Service
    include StudyGroupValidation

    def initialize(
      attributes:,
      study_group_model: StudyGroup,
      academic_year_model: AcademicYear,
      teacher_model: Teacher,
      serializer: Admin::StudyGroupSerializer
    )
      @attributes          = attributes.is_a?(Hash) ? attributes : {}
      @study_group_model   = study_group_model
      @academic_year_model = academic_year_model
      @teacher_model       = teacher_model
      @serializer          = serializer
    end

    private

    def perform
      attrs, error = validate_common_attributes(@attributes, teacher_model: @teacher_model)
      return error if error

      academic_year_id = parse_integer_id(fetch_attr(@attributes, 'academic_year_id'))
      academic_year = academic_year_id && @academic_year_model.where(id: academic_year_id).first
      return failure('academic_year_not_found', status: 422) unless academic_year

      if @study_group_model.where(name: attrs[:name], academic_year_id: academic_year.id).any?
        return failure('study_group_name_taken', status: 409)
      end

      group = @study_group_model.create(
        name: attrs[:name],
        grade_level: attrs[:grade_level],
        academic_year_id: academic_year.id,
        homeroom_teacher_id: attrs[:homeroom_teacher_id]
      )
      success(@serializer.render_as_hash(group), status: 201)
    rescue Sequel::UniqueConstraintViolation
      failure('study_group_name_taken', status: 409)
    end
  end
end
