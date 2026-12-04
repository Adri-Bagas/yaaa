class StudyGroup < Sequel::Model
  plugin :timestamps

  many_to_one :academic_year
  many_to_one :homeroom_teacher, class: :Teacher, key: :homeroom_teacher_id
  one_to_many :student_enrollments
  one_to_many :schedules

  dataset_module do
    def active
      where(deleted_at: nil)
    end
  end
end
