class Student < Sequel::Model
  plugin :timestamps

  SEARCH_COLUMNS = %i[name local_student_id national_student_id].freeze

  many_to_one :user
  one_to_many :student_enrollments
  one_to_many :attendances
  one_to_many :request_attendances

  dataset_module do
    def active
      where(deleted_at: nil)
    end
  end

  def current_enrollment
    active_year = AcademicYear.active.first
    enrollments = student_enrollments_dataset.where(status: 'active')

    if active_year
      enrollment = enrollments.where(academic_year_id: active_year.id).first
      return enrollment if enrollment
    end

    enrollments.order(Sequel.desc(:academic_year_id)).first
  end

  def current_study_group
    current_enrollment&.study_group
  end
end