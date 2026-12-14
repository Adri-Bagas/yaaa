module AcademicYears
  # Activates one academic year while deactivating all others atomically.
  class ActivateService < Service
    def initialize(id:)
      @id = id
    end

    private

    def perform
      academic_year = AcademicYear.where(id: @id).first
      return failure('academic_year_not_found', status: 404) unless academic_year

      DB.transaction do
        AcademicYear.exclude(id: academic_year.id).update(is_active: false)
        academic_year.update(is_active: true)
      end

      Helpers::CommsEventEmitter.emit('academic_year.activated', { academic_year_id: academic_year.id })

      success(AcademicYearSerializer.render_as_hash(academic_year), status: 200)
    end
  end
end
