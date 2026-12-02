Sequel.migration do
  change do
    create_table(:study_groups) do
      primary_key :id
      String :name, null: false
      Integer :grade_level, null: false

      foreign_key :academic_year_id, :academic_years, on_delete: :restrict

      DateTime :created_at, default: Sequel::CURRENT_TIMESTAMP
      DateTime :updated_at
      DateTime :deleted_at

      unique %i[name academic_year_id]
    end
  end
end
