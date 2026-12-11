module Helpers
  # Resource-aware authorization for the current user.
  class AccessScope
    ROLE_ORDER = %w[admin teacher homeroom student staff].freeze

    attr_reader :user, :teacher, :student, :homeroom_groups, :taught_group_ids

    def initialize(user, teacher: nil, student: nil, homeroom_groups: nil, taught_group_ids: nil)
      @user = user
      @teacher = teacher || user.teacher
      @student = student || user.student
      @homeroom_groups = homeroom_groups || load_homeroom_groups
      @taught_group_ids = taught_group_ids || load_taught_group_ids
    end

    def roles
      @roles ||= begin
        names = user.role_names.map { |name| name.to_s.downcase }
        names << 'homeroom' if homeroom?

        ROLE_ORDER.select { |role| names.include?(role) }
      end
    end

    def admin?
      roles.include?('admin')
    end

    def teacher?
      roles.include?('teacher')
    end

    def student?
      roles.include?('student')
    end

    def staff?
      roles.include?('staff')
    end

    def homeroom?
      homeroom_groups.any?
    end

    def homeroom_of?(group)
      group_id = extract_id(group)
      homeroom_groups.any? { |homeroom_group| homeroom_group.id == group_id }
    end

    def homeroom_group_ids
      homeroom_groups.map(&:id)
    end

    # Groups whose students this teacher may see: the ones they teach and the
    # ones they are wali of.
    def visible_group_ids
      (taught_group_ids + homeroom_group_ids).uniq
    end

    # Roster and corrections: the lesson's own teacher, or the wali of its group.
    def manages_schedule?(schedule)
      return false unless teacher

      schedule.teacher_id == teacher.id || homeroom_of?(schedule.study_group_id)
    end

    def reviews_group?(group)
      homeroom_of?(group) || @taught_group_ids.include?(extract_id(group))
    end

    def current_study_group
      student&.current_study_group
    end

    private

    def extract_id(group)
      group.respond_to?(:id) ? group.id : group
    end

    def load_homeroom_groups
      return [] unless teacher

      teacher.homeroom_groups_dataset.order(:name).all
    end

    def load_taught_group_ids
      return [] unless teacher

      Schedule.where(teacher_id: teacher.id, deleted_at: nil).select_map(:study_group_id).uniq
    end
  end
end
