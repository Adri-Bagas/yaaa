module Accounts
  # Orchestrates account creation (User, UserRole, profile, and optional enrollment) in one transaction.
  class CreateService < Service
    ALLOWED_KINDS = %w[student teacher admin].freeze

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
      serializer: AccountSerializer,
      user_provisioner: Users::ProvisionService,
      role_assigner: Roles::EnsureAssignedService,
      profile_creator: Accounts::CreateProfileService,
      enrollment_creator: Enrollments::CreateService
    )
      @attributes         = attributes.is_a?(Hash) ? attributes : {}
      @user_model         = user_model
      @role_model         = role_model
      @user_role_model    = user_role_model
      @student_model      = student_model
      @teacher_model      = teacher_model
      @staff_model        = staff_model
      @study_group_model  = study_group_model
      @enrollment_model   = enrollment_model
      @db                 = db
      @serializer         = serializer
      @user_provisioner   = user_provisioner
      @role_assigner      = role_assigner
      @profile_creator    = profile_creator
      @enrollment_creator = enrollment_creator
    end

    private

    def perform
      kind = fetch_attr('kind').to_s.strip.downcase
      return failure('invalid_kind', status: 422) unless ALLOWED_KINDS.include?(kind)

      study_group_id, group_error = validate_optional_study_group
      return group_error if group_error

      user = nil
      failure_result = nil

      @db.transaction do
        user = run_step!(@user_provisioner.call(
          name: fetch_attr('name'),
          email: fetch_attr('email'),
          password: fetch_attr('password'),
          user_model: @user_model
        ))

        run_step!(@role_assigner.call(
          user_id: user.id,
          role_name: kind,
          role_model: @role_model,
          user_role_model: @user_role_model
        ))

        profile = run_step!(@profile_creator.call(
          kind: kind,
          user: user,
          attributes: @attributes,
          student_model: @student_model,
          teacher_model: @teacher_model,
          staff_model: @staff_model
        ))

        if kind == 'student' && study_group_id
          run_step!(@enrollment_creator.call(
            attributes: { student_id: profile.id, study_group_id: study_group_id },
            student_model: @student_model,
            study_group_model: @study_group_model,
            enrollment_model: @enrollment_model
          ))
        end
      rescue StepFailure => e
        failure_result = e.result
        raise Sequel::Rollback
      end

      return failure_result if failure_result

      loaded = @user_model.eager(:roles).where(id: user.id).first || user
      success(@serializer.render_as_hash(loaded), status: 201)
    end

    StepFailure = Class.new(StandardError) do
      attr_reader :result

      def initialize(result)
        @result = result
        super(result.errors.join(','))
      end
    end

    def run_step!(result)
      raise StepFailure, result if result.failure?

      result.data
    end

    def validate_optional_study_group
      raw_id = fetch_attr('study_group_id')
      return [nil, nil] if raw_id.nil? || (raw_id.is_a?(String) && raw_id.strip.empty?)

      group_id = parse_integer_id(raw_id)
      group = group_id && @study_group_model.active.where(id: group_id).first
      return [nil, failure('study_group_not_found', status: 422)] unless group

      [group.id, nil]
    end

    def fetch_attr(key)
      @attributes.key?(key) ? @attributes[key] : @attributes[key.to_sym]
    end

    def parse_integer_id(value)
      return nil if value.nil? || value == true || value == false
      return value if value.is_a?(Integer)
      return nil unless value.is_a?(String) && value.strip.match?(/\A\d+\z/)

      value.strip.to_i
    end
  end
end
