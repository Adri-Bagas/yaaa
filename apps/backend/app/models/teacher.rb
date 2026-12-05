class Teacher < Sequel::Model
  plugin :timestamps

  SEARCH_COLUMNS = %i[name employee_number].freeze

  many_to_one :user
  one_to_many :schedules
  one_to_many :homeroom_groups, class: :StudyGroup, key: :homeroom_teacher_id

  dataset_module do
    def active
      where(deleted_at: nil)
    end
  end
end