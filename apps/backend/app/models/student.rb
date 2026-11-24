# Student model
class Student < Sequel::Model
  many_to_one :user
  one_to_many :student_enrollments
  one_to_many :attendances

  def self.for_user(user_id)
    first(user_id: user_id, deleted_at: nil)
  end

  # Weekly schedules of the study groups this student is actively enrolled in
  def schedules_dataset
    group_ids = StudentEnrollment.active.where(student_id: id).select(:study_group_id)
    Schedule.live.where(study_group_id: group_ids)
  end
end
