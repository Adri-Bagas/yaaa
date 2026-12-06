class StudentEnrollment < Sequel::Model
  plugin :timestamps

  many_to_one :student
  many_to_one :study_group
  many_to_one :academic_year

  dataset_module do
    def active
      where(status: "active", deleted_at: nil)
    end
  end
end
