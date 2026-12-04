module Admin
  # Creates an inactive academic year after validating the YYYY/YYYY label.
  class CreateAcademicYearService < Service
    def initialize(attributes:, model: AcademicYear, serializer: Admin::AcademicYearSerializer)
      @attributes = attributes.is_a?(Hash) ? attributes : {}
      @model      = model
      @serializer = serializer
    end

    private

    def perform
      raw_year = @attributes.key?('year') ? @attributes['year'] : @attributes[:year]
      return failure('year_required', status: 422) if raw_year.nil? || raw_year.to_s.strip.empty?

      year_label = AcademicYearLabel.normalize(raw_year)
      return failure('invalid_academic_year', status: 422) unless year_label
      return failure('academic_year_exists', status: 409) if @model.where(year: year_label).any?

      academic_year = @model.create(year: year_label, is_active: false)
      success(@serializer.render_as_hash(academic_year), status: 201)
    rescue Sequel::UniqueConstraintViolation
      failure('academic_year_exists', status: 409)
    end
  end
end
