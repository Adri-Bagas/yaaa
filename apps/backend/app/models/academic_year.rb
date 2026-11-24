# A school year such as "2026/2027"; exactly one is active at a time
class AcademicYear < Sequel::Model
  one_to_many :study_groups

  def self.active
    first(is_active: true)
  end
end
