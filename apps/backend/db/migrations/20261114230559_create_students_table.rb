Sequel.migration do
  change do
    create_table :students do
      primary_key :id
      String :national_student_id, unique: true, null: false
      String :local_student_id, unique: true, null: false
      String :name, null: false
      String :cohort_year, null: false

      foreign_key :user_id, :users, on_delete: :set_null, unique: true

      DateTime :created_at, default: Sequel::CURRENT_TIMESTAMP
      DateTime :updated_at
      DateTime :deleted_at
    end
  end
end
