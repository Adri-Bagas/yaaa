module Admin
  # Tahun ajaran: list, add, and choose the active one
  class AcademicYearsController < BaseController
    YEAR = %r{\A(\d{4})/(\d{4})\z}

    def index
      years = AcademicYear.order(Sequel.desc(:year)).all
      groups = StudyGroup.live.group_and_count(:academic_year_id).to_hash(:academic_year_id, :count)
      json_response(years.map { |y| render(y).merge(study_groups: groups.fetch(y.id, 0)) })
    end

    def create
      year = text('year')
      match = YEAR.match(year)
      return halt_error(422, 'Tulis tahun ajaran seperti 2026/2027') unless match && match[2].to_i == match[1].to_i + 1
      return halt_error(409, 'Tahun ajaran itu sudah ada') if AcademicYear.first(year: year)

      json_response(render(AcademicYear.create(year: year, is_active: false)), status: 201)
    end

    # Exactly one active year: switch them in one transaction
    def activate
      year = AcademicYear[params[:id]]
      return halt_error(404, 'Tahun ajaran tidak ditemukan') unless year

      DB.transaction do
        AcademicYear.where(is_active: true).update(is_active: false)
        year.update(is_active: true)
      end
      json_response(render(year.refresh))
    end

    action :index, :create, :activate

    private

    def render(year) = { id: year.id, year: year.year, is_active: year.is_active }
  end
end
