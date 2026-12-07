module AcademicYears
  # Creates an inactive academic year after validating the YYYY/YYYY label.
  class CreateService < Service
    include Concerns::Attributes

    def initialize(attributes:)
      @attributes = attributes.is_a?(Hash) ? attributes : {}
    end

    private

    def perform
      raw_year = fetch_attr(@attributes, 'year')
      return failure('year_required', status: 422) if raw_year.nil? || raw_year.to_s.strip.empty?

      year_label = AcademicYear.normalize_label(raw_year)
      return failure('invalid_academic_year', status: 422) unless year_label
      return failure('academic_year_exists', status: 409) if AcademicYear.where(year: year_label).any?

      academic_year = AcademicYear.create(year: year_label, is_active: false)
      success(AcademicYearSerializer.render_as_hash(academic_year), status: 201)
    rescue Sequel::UniqueConstraintViolation
      failure('academic_year_exists', status: 409)
    end
  end
end
