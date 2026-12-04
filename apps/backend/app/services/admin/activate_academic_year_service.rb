module Admin
  # Activates one academic year while deactivating all others atomically.
  class ActivateAcademicYearService < Service
    def initialize(id:, model: AcademicYear, db: DB, serializer: Admin::AcademicYearSerializer)
      @id         = id
      @model      = model
      @db         = db
      @serializer = serializer
    end

    private

    def perform
      academic_year = nil

      @db.transaction do
        academic_year = @model.where(id: @id).first
        return failure('academic_year_not_found', status: 404) unless academic_year

        @model.exclude(id: academic_year.id).update(is_active: false)
        academic_year.update(is_active: true)
      end

      success(@serializer.render_as_hash(academic_year), status: 200)
    end
  end
end
