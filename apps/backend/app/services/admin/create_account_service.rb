require 'uri'

module Admin
  # Creates a User, UserRole, domain profile (Student/Teacher/Staff), and optional enrollment in one transaction.
  class CreateAccountService < Service
    ALLOWED_KINDS = %w[student teacher admin].freeze
    MIN_PASSWORD_LENGTH = 8

    def initialize(
      attributes:,
      user_model: User,
      role_model: Role,
      user_role_model: UserRole,
      student_model: Student,
      teacher_model: Teacher,
      staff_model: Staff,
      study_group_model: StudyGroup,
      enrollment_model: StudentEnrollment,
      db: DB,
      serializer: Admin::AccountSerializer
    )
      @attributes        = attributes.is_a?(Hash) ? attributes : {}
      @user_model        = user_model
      @role_model        = role_model
      @user_role_model   = user_role_model
      @student_model     = student_model
      @teacher_model     = teacher_model
      @staff_model       = staff_model
      @study_group_model = study_group_model
      @enrollment_model  = enrollment_model
      @db                = db
      @serializer        = serializer
    end

    private

    def perform
      input, error = validate_inputs
      return error if error

      user = nil
      @db.transaction do
        user = @user_model.create(name: input[:name], email: input[:email], password: input[:password])
        role = find_or_create_role(input[:kind])
        @user_role_model.create(user_id: user.id, role_id: role.id)

        profile = create_profile!(user, input)
        enroll_if_requested!(profile, input[:study_group]) if input[:kind] == 'student'
      end

      loaded = @user_model.eager(:roles).where(id: user.id).first || user
      success(@serializer.render_as_hash(loaded), status: 201)
    rescue Sequel::UniqueConstraintViolation => e
      failure(conflict_code_for(e), status: 409)
    end

    def validate_inputs
      kind = attr_str('kind').downcase
      return [nil, failure('invalid_kind', status: 422)] unless ALLOWED_KINDS.include?(kind)

      name = attr_str('name')
      return [nil, failure('name_required', status: 422)] if name.empty?

      email = attr_str('email').downcase
      return [nil, failure('email_required', status: 422)] if email.empty?
      return [nil, failure('invalid_email', status: 422)] unless email.match?(URI::MailTo::EMAIL_REGEXP)
      return [nil, failure('email_already_exists', status: 409)] if @user_model.where(email: email).any?

      password = fetch_attr('password').to_s
      return [nil, failure('password_too_short', status: 422)] if password.length < MIN_PASSWORD_LENGTH

      study_group, group_error = validate_optional_study_group
      return [nil, group_error] if group_error

      profile_attrs, profile_error = validate_profile_inputs(kind)
      return [nil, profile_error] if profile_error

      [
        profile_attrs.merge(
          kind: kind,
          name: name,
          email: email,
          password: password,
          study_group: study_group
        ),
        nil
      ]
    end

    def validate_optional_study_group
      raw_id = fetch_attr('study_group_id')
      return [nil, nil] if raw_id.nil? || (raw_id.is_a?(String) && raw_id.strip.empty?)

      group_id = parse_integer_id(raw_id)
      group = group_id && @study_group_model.active.where(id: group_id).first
      return [nil, failure('study_group_not_found', status: 422)] unless group

      [group, nil]
    end

    def validate_profile_inputs(kind)
      if kind == 'student'
        local_id = attr_str('local_student_id')
        return [nil, failure('local_student_id_required', status: 422)] if local_id.empty?

        national_id = attr_str('national_student_id')
        return [nil, failure('national_student_id_required', status: 422)] if national_id.empty?

        cohort_year = attr_str('cohort_year')
        return [nil, failure('cohort_year_required', status: 422)] if cohort_year.empty?

        if @student_model.where(local_student_id: local_id).any? ||
           @student_model.where(national_student_id: national_id).any?
          return [nil, failure('student_number_taken', status: 409)]
        end

        [
          {
            local_student_id: local_id,
            national_student_id: national_id,
            cohort_year: cohort_year
          },
          nil
        ]
      else
        employee_number = attr_str('employee_number')
        return [nil, failure('employee_number_required', status: 422)] if employee_number.empty?

        profile_model = kind == 'teacher' ? @teacher_model : @staff_model
        if profile_model.where(employee_number: employee_number).any?
          return [nil, failure('employee_number_taken', status: 409)]
        end

        [{ employee_number: employee_number }, nil]
      end
    end

    def find_or_create_role(kind)
      @role_model.where(name: kind).first || @role_model.create(name: kind)
    end

    def create_profile!(user, input)
      case input[:kind]
      when 'student'
        @student_model.create(
          user_id: user.id,
          name: input[:name],
          local_student_id: input[:local_student_id],
          national_student_id: input[:national_student_id],
          cohort_year: input[:cohort_year]
        )
      when 'teacher'
        @teacher_model.create(
          user_id: user.id,
          name: input[:name],
          employee_number: input[:employee_number],
          work_email: input[:email]
        )
      when 'admin'
        @staff_model.create(
          user_id: user.id,
          name: input[:name],
          employee_number: input[:employee_number]
        )
      end
    end

    def enroll_if_requested!(student, study_group)
      return unless study_group

      existing = @enrollment_model.where(
        student_id: student.id,
        academic_year_id: study_group.academic_year_id
      ).first

      if existing
        existing.update(study_group_id: study_group.id, status: 'active', deleted_at: nil)
      else
        @enrollment_model.create(
          student_id: student.id,
          study_group_id: study_group.id,
          academic_year_id: study_group.academic_year_id,
          status: 'active'
        )
      end
    end

    def conflict_code_for(error)
      msg = error.message.to_s.downcase
      return 'student_number_taken' if msg.include?('student_id') || msg.include?('students')
      return 'employee_number_taken' if msg.include?('employee_number')

      'email_already_exists'
    end

    def fetch_attr(key)
      @attributes.key?(key) ? @attributes[key] : @attributes[key.to_sym]
    end

    def attr_str(key)
      fetch_attr(key).to_s.strip
    end

    def parse_integer_id(value)
      return nil if value.nil? || value == true || value == false
      return value if value.is_a?(Integer)
      return nil unless value.is_a?(String) && value.strip.match?(/\A\d+\z/)

      value.strip.to_i
    end
  end
end
