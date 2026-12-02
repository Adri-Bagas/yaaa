Sequel.migration do
  up do
    create_enum :student_enrollment_status, %i[active retained promoted graduated]

    create_table(:student_enrollments) do
      primary_key :id

      foreign_key :student_id, :students, on_delete: :restrict
      foreign_key :study_group_id, :study_groups, on_delete: :restrict
      foreign_key :academic_year_id, :academic_years, on_delete: :restrict

      column :status, :student_enrollment_status, null: false, default: 'active'

      DateTime :created_at, default: Sequel::CURRENT_TIMESTAMP
      DateTime :updated_at
      DateTime :deleted_at

      unique %i[student_id academic_year_id]
    end
  end

  down do
    drop_table :student_enrollments
    drop_enum :student_enrollment_status
  end
end
