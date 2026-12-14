module Students
  # Updates a student profile. The linked user row (login email, password,
  # device) is deliberately out of reach: staff edit school data, not accounts.
  class UpdateService < Service
    include Concerns::Attributes

    def initialize(id:, attributes:)
      @id = id
      @attributes = attributes.is_a?(Hash) ? attributes : {}
    end

    private

    def perform
      student = Student.active.first(id: @id)
      return failure('student_not_found', status: 404) unless student
      return failure('user_id_not_editable', status: 422) if user_id_supplied?

      name = attr_str(@attributes, 'name')
      return failure('name_required', status: 422) if name.empty?

      local_id = attr_str(@attributes, 'local_student_id')
      return failure('local_student_id_required', status: 422) if local_id.empty?

      national_id = attr_str(@attributes, 'national_student_id')
      return failure('national_student_id_required', status: 422) if national_id.empty?

      cohort_year = attr_str(@attributes, 'cohort_year')
      return failure('cohort_year_required', status: 422) if cohort_year.empty?

      if Student.where(local_student_id: local_id).exclude(id: student.id).any? ||
         Student.where(national_student_id: national_id).exclude(id: student.id).any?
        return failure('student_number_taken', status: 409)
      end

      student.update(
        name: name,
        local_student_id: local_id,
        national_student_id: national_id,
        cohort_year: cohort_year
      )

      success(StudentSerializer.render_as_hash(student), status: 200)
    rescue Sequel::UniqueConstraintViolation
      failure('student_number_taken', status: 409)
    end

    def user_id_supplied?
      @attributes.key?('user_id') || @attributes.key?(:user_id)
    end
  end
end
