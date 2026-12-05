module Accounts
  # Validates and creates the domain profile (Student, Teacher, or Staff) linked to a User.
  class CreateProfileService < Service
    ALLOWED_KINDS = %w[student teacher admin].freeze

    def initialize(
      kind:,
      user:,
      attributes:,
      student_model: Student,
      teacher_model: Teacher,
      staff_model: Staff
    )
      @kind          = kind.to_s.downcase.strip
      @user          = user
      @attributes    = attributes.is_a?(Hash) ? attributes : {}
      @student_model = student_model
      @teacher_model = teacher_model
      @staff_model   = staff_model
    end

    private

    def perform
      return failure('invalid_kind', status: 422) unless ALLOWED_KINDS.include?(@kind)

      case @kind
      when 'student' then create_student_profile
      when 'teacher' then create_teacher_profile
      when 'admin'   then create_staff_profile
      end
    rescue Sequel::UniqueConstraintViolation => e
      msg = e.message.to_s.downcase
      code = msg.include?('employee_number') ? 'employee_number_taken' : 'student_number_taken'
      failure(code, status: 409)
    end

    def create_student_profile
      local_id = attr_str('local_student_id')
      return failure('local_student_id_required', status: 422) if local_id.empty?

      national_id = attr_str('national_student_id')
      return failure('national_student_id_required', status: 422) if national_id.empty?

      cohort_year = attr_str('cohort_year')
      return failure('cohort_year_required', status: 422) if cohort_year.empty?

      if @student_model.where(local_student_id: local_id).any? ||
         @student_model.where(national_student_id: national_id).any?
        return failure('student_number_taken', status: 409)
      end

      profile = @student_model.create(
        user_id: @user.id,
        name: @user.name,
        local_student_id: local_id,
        national_student_id: national_id,
        cohort_year: cohort_year
      )
      success(profile, status: 201)
    end

    def create_teacher_profile
      employee_number = attr_str('employee_number')
      return failure('employee_number_required', status: 422) if employee_number.empty?
      return failure('employee_number_taken', status: 409) if @teacher_model.where(employee_number: employee_number).any?

      profile = @teacher_model.create(
        user_id: @user.id,
        name: @user.name,
        employee_number: employee_number,
        work_email: @user.email
      )
      success(profile, status: 201)
    end

    def create_staff_profile
      employee_number = attr_str('employee_number')
      return failure('employee_number_required', status: 422) if employee_number.empty?
      return failure('employee_number_taken', status: 409) if @staff_model.where(employee_number: employee_number).any?

      profile = @staff_model.create(
        user_id: @user.id,
        name: @user.name,
        employee_number: employee_number
      )
      success(profile, status: 201)
    end

    def fetch_attr(key)
      @attributes.key?(key) ? @attributes[key] : @attributes[key.to_sym]
    end

    def attr_str(key)
      fetch_attr(key).to_s.strip
    end
  end
end
