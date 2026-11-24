# A student's place in a study group for one academic year
class StudentEnrollment < Sequel::Model
  many_to_one :student
  many_to_one :study_group

  dataset_module do
    def active
      where(status: 'active', deleted_at: nil)
    end
  end

  # The study group a student is actively enrolled in, or nil
  def self.active_group_id(student_id)
    active.where(student_id: student_id).get(:study_group_id)
  end
end
