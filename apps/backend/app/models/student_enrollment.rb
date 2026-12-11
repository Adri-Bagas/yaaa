class StudentEnrollment < Sequel::Model
  plugin :timestamps

  many_to_one :student
  many_to_one :study_group
  many_to_one :academic_year

  dataset_module do
    def active
      where(status: 'active', deleted_at: nil)
    end
  end

  # The study group a student is actively enrolled in, or nil.
  def self.active_group_id(student_id)
    active.where(student_id: student_id).get(:study_group_id)
  end
end
