class AcademicYear < Sequel::Model
  LABEL_FORMAT = /\A(\d{4})\/(\d{4})\z/.freeze

  one_to_many :study_groups
  one_to_many :student_enrollments

  dataset_module do
    def active
      where(is_active: true)
    end
  end

  def self.normalize_label(value)
    return nil unless value.is_a?(String)

    label = value.strip
    match = LABEL_FORMAT.match(label)
    return nil unless match

    first_year = match[1].to_i
    second_year = match[2].to_i
    return nil unless second_year == first_year + 1

    label
  end

  def self.valid_label?(value)
    !normalize_label(value).nil?
  end
end