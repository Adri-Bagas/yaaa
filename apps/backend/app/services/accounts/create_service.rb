module Accounts
  # Orchestrates account creation (User, UserRole, profile, and optional enrollment) in one transaction.
  class CreateService < Service
    include Concerns::Attributes

    def initialize(attributes:)
      @attributes = attributes.is_a?(Hash) ? attributes : {}
      @failure_result = nil
    end

    private

    def perform
      kind = attr_str(@attributes, 'kind').downcase
      return failure('invalid_kind', status: 422) unless Accounts::KINDS.include?(kind)

      study_group_id, group_error = validate_optional_study_group
      return group_error if group_error

      user = nil

      DB.transaction do
        user_result = Users::CreateService.call(
          name: fetch_attr(@attributes, 'name'),
          email: fetch_attr(@attributes, 'email'),
          password: fetch_attr(@attributes, 'password')
        )
        abort_transaction(user_result) unless user_result.success?
        user = user_result.data

        role_result = Roles::EnsureAssignedService.call(user_id: user.id, role_name: kind)
        abort_transaction(role_result) unless role_result.success?

        profile_result = Accounts::CreateProfileService.call(
          kind: kind,
          user: user,
          attributes: @attributes
        )
        abort_transaction(profile_result) unless profile_result.success?

        enroll_student(profile_result.data, study_group_id) if kind == 'student' && study_group_id
      end

      return @failure_result if @failure_result

      loaded = User.eager(:roles).where(id: user.id).first || user
      Helpers::CommsEventEmitter.emit('directory.changed', { kind: 'account', id: user.id })
      success(AccountSerializer.render_as_hash(loaded), status: 201)
    end

    def enroll_student(profile, study_group_id)
      enroll_result = Enrollments::CreateService.call(
        attributes: { student_id: profile.id, study_group_id: study_group_id }
      )
      abort_transaction(enroll_result) unless enroll_result.success?
    end

    def abort_transaction(result)
      @failure_result = result
      raise Sequel::Rollback
    end

    def validate_optional_study_group
      raw_id = fetch_attr(@attributes, 'study_group_id')
      return [nil, nil] if raw_id.nil? || (raw_id.is_a?(String) && raw_id.strip.empty?)

      group_id = parse_integer_id(raw_id)
      group = group_id && StudyGroup.active.where(id: group_id).first
      return [nil, failure('study_group_not_found', status: 422)] unless group

      [group.id, nil]
    end
  end
end
