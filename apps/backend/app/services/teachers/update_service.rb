module Teachers
  # Updates a teacher profile. The linked user row (login email, password,
  # device) is deliberately out of reach: staff edit school data, not accounts.
  class UpdateService < Service
    include Concerns::Attributes

    def initialize(id:, attributes:)
      @id = id
      @attributes = attributes.is_a?(Hash) ? attributes : {}
    end

    private

    def perform
      teacher = Teacher.active.first(id: @id)
      return failure('teacher_not_found', status: 404) unless teacher
      return failure('user_id_not_editable', status: 422) if user_id_supplied?

      name = attr_str(@attributes, 'name')
      return failure('name_required', status: 422) if name.empty?

      employee_number = attr_str(@attributes, 'employee_number')
      return failure('employee_number_required', status: 422) if employee_number.empty?

      if Teacher.where(employee_number: employee_number).exclude(id: teacher.id).any?
        return failure('employee_number_taken', status: 409)
      end

      teacher.update(name: name, employee_number: employee_number)

      success(TeacherSerializer.render_as_hash(teacher), status: 200)
    rescue Sequel::UniqueConstraintViolation
      failure('employee_number_taken', status: 409)
    end

    def user_id_supplied?
      @attributes.key?('user_id') || @attributes.key?(:user_id)
    end
  end
end
