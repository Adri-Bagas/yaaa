module Staffs
  # Full profile for one staff member: login account and school data. Staff have
  # no class or schedule.
  class ShowService < Service
    def initialize(id:)
      @id = id
    end

    private

    def perform
      staff = Staff.active.eager(:user).first(id: @id)
      return failure('staff_not_found', status: 404) unless staff

      success(
        {
          account: staff.user && AccountSerializer.render_as_hash(staff.user),
          staff: StaffSerializer.render_as_hash(staff)
        },
        status: 200
      )
    end
  end
end
