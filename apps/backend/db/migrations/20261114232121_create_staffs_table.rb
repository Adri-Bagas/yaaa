Sequel.migration do
  change do
    create_table(:staffs) do
      primary_key :id
      String :employee_number, unique: true, null: false
      String :name, null: false
      # String :work_email, unique: true
      # String :phone_number, unique: true

      foreign_key :user_id, :users, on_delete: :set_null, unique: true

      DateTime :created_at, default: Sequel::CURRENT_TIMESTAMP
      DateTime :updated_at
      DateTime :deleted_at
    end
  end
end
