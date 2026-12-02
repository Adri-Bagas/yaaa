Sequel.migration do
  change do
    create_table(:user_devices) do
      primary_key :id
      foreign_key :user_id, :users, on_delete: :set_null, unique: true

      String :uid, null: false, unique: true
      String :device_name, null: false
      String :public_key, null: false, unique: true
      DateTime :last_used_at

      DateTime :created_at, default: Sequel::CURRENT_TIMESTAMP
      DateTime :updated_at
      DateTime :deleted_at
    end
  end
end
