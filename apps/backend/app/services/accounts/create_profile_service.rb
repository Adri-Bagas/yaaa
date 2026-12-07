module Accounts
  # Validates and creates the domain profile (Student, Teacher, or Staff) linked to a User.
  class CreateProfileService < Service
    include Concerns::Attributes

    def initialize(kind:, user:, attributes:)
      @kind       = kind.to_s.downcase.strip
      @user       = user
      @attributes = attributes.is_a?(Hash) ? attributes : {}
    end

    private

    def perform
      return failure('invalid_kind', status: 422) unless Accounts::KINDS.include?(@kind)

      case @kind
      when 'student' then create_student_profile
      when 'teacher' then create_teacher_profile
      when 'admin'   then create_staff_profile
      end
    rescue Sequel::UniqueConstraintViolation
      failure(profile_number_taken_error, status: 409)
    end

    def create_student_profile
      local_id = attr_str(@attributes, 'local_student_id')
      return failure('local_student_id_required', status: 422) if local_id.empty?

      national_id = attr_str(@attributes, 'national_student_id')
      return failure('national_student_id_required', status: 422) if national_id.empty?

      cohort_year = attr_str(@attributes, 'cohort_year')
      return failure('cohort_year_required', status: 422) if cohort_year.empty?

      if Student.where(local_student_id: local_id).any? ||
         Student.where(national_student_id: national_id).any?
        return failure('student_number_taken', status: 409)
      end

      profile = Student.create(
        user_id: @user.id,
        name: @user.name,
        local_student_id: local_id,
        national_student_id: national_id,
        cohort_year: cohort_year
      )
      success(profile, status: 201)
    end

    def create_teacher_profile
      employee_number = attr_str(@attributes, 'employee_number')
      return failure('employee_number_required', status: 422) if employee_number.empty?
      return failure('employee_number_taken', status: 409) if Teacher.where(employee_number: employee_number).any?

      profile = Teacher.create(
        user_id: @user.id,
        name: @user.name,
        employee_number: employee_number,
        work_email: @user.email
      )
      success(profile, status: 201)
    end

    def create_staff_profile
      employee_number = attr_str(@attributes, 'employee_number')
      return failure('employee_number_required', status: 422) if employee_number.empty?
      return failure('employee_number_taken', status: 409) if Staff.where(employee_number: employee_number).any?

      profile = Staff.create(
        user_id: @user.id,
        name: @user.name,
        employee_number: employee_number
      )
      success(profile, status: 201)
    end

    def profile_number_taken_error
      @kind == 'student' ? 'student_number_taken' : 'employee_number_taken'
    end
  end
end
