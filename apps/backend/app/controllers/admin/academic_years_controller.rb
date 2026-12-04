module Admin
  # Controller for managing academic years.
  class AcademicYearsController < Controller
    # GET /api/admin/academic-years
    def index
      authorize!('admin')

      years = AcademicYear.order(Sequel.desc(:year)).all
      year_ids = years.map(&:id)
      counts = if year_ids.empty?
                 {}
               else
                 StudyGroup.active
                           .where(academic_year_id: year_ids)
                           .group_and_count(:academic_year_id)
                           .naked
                           .as_hash(:academic_year_id, :count)
               end

      json_response(
        Admin::AcademicYearSerializer.render_as_hash(years, study_group_counts: counts)
      )
    end

    # POST /api/admin/academic-years
    def create
      authorize!('admin')
      render_service(Admin::CreateAcademicYearService.call(attributes: parse_json_object))
    end

    # POST /api/admin/academic-years/:id/activate
    def activate(id = params[:id])
      authorize!('admin')
      render_service(Admin::ActivateAcademicYearService.call(id: id))
    end
  end
end
