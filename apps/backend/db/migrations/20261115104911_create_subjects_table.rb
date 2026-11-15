Sequel.migration do
  change do
    create_table(:subjects) do
      primary_key :id

      String :name, null: false
      Integer :grade_level, null: false

      DateTime :created_at, default: Sequel::CURRENT_TIMESTAMP
      DateTime :updated_at
      DateTime :deleted_at
    end
  end
end
