Sequel.migration do
  change do
    create_table(:users) do
      primary_key :id
      String :name, null: false
      String :email, null: false, unique: true
      String :password_hash, null: false
      Boolean :is_active, default: true, null: false
      DateTime :email_verified_at
      DateTime :last_login_at
      DateTime :created_at, default: Sequel::CURRENT_TIMESTAMP
      DateTime :updated_at
      DateTime :deleted_at
    end
  end
end
