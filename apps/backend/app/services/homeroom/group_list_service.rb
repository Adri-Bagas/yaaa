module Homeroom
  # The groups the caller is wali of, with how many students are enrolled.
  class GroupListService < Service
    def initialize(user:)
      @user = user
    end

    private

    def perform
      scope = Helpers::AccessScope.new(@user)
      return failure('forbidden', status: 403) unless scope.homeroom?

      groups = StudyGroup.active
                         .where(id: scope.homeroom_group_ids)
                         .eager(:academic_year)
                         .order(:name)
                         .all
      counts = StudentEnrollment.active
                                .where(study_group_id: groups.map(&:id))
                                .group_and_count(:study_group_id)
                                .to_hash(:study_group_id, :count)

      success({ groups: groups, counts: counts })
    end
  end
end
