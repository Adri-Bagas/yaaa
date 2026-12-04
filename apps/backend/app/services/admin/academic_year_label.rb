module Admin
  # Validates and normalizes YYYY/YYYY academic year labels (e.g. "2026/2027").
  module AcademicYearLabel
    FORMAT = /\A(\d{4})\/(\d{4})\z/.freeze

    module_function

    def normalize(value)
      return nil unless value.is_a?(String)

      label = value.strip
      match = FORMAT.match(label)
      return nil unless match

      first_year = match[1].to_i
      second_year = match[2].to_i
      return nil unless second_year == first_year + 1

      label
    end

    def valid?(value)
      !normalize(value).nil?
    end
  end
end
