class AcademicYear < Sequel::Model
  one_to_many :study_groups
  one_to_many :student_enrollments

  dataset_module do
    def active
      where(is_active: true)
    end
  end
end
