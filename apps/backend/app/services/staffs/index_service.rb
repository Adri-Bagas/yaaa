module Staffs
  # Lists staff (TU) profiles for the admin panel.
  class IndexService < Service
    def initialize(query: nil)
      @query = query
    end

    private

    def perform
      dataset = Helpers::Searchable.apply(Staff.active, @query, Staff::SEARCH_COLUMNS)
      staffs = dataset.eager(:user).order(:name).all

      success(StaffSerializer.render_as_hash(staffs))
    end
  end
end
