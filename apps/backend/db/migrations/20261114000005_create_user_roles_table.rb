Sequel.migration do
  change do
    create_table(:user_roles) do
      foreign_key :user_id, :users, on_delete: :cascade
      foreign_key :role_id, :roles, on_delete: :cascade
      # primary_key %i[user_id role_id] # Just in case, there might be a teacher whose kid is a student
    end
  end
end
