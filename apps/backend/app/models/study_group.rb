# A class of students (e.g. "7A") in one academic year
class StudyGroup < Sequel::Model
  many_to_one :academic_year
  many_to_one :homeroom_teacher, class: :Teacher
  one_to_many :schedules
  one_to_many :student_enrollments

  dataset_module do
    def live
      where(deleted_at: nil)
    end
  end

  # Actively enrolled students, ordered by name
  def students
    Student.where(id: StudentEnrollment.active.where(study_group_id: id).select(:student_id), deleted_at: nil)
           .order(:name).all
  end
end
