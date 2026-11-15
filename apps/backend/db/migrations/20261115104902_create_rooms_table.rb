Sequel.migration do
  change do
    create_table(:rooms) do
      primary_key :id

      String :name, null: false
      foreign_key :venue_id, :venues, null: false, on_delete: :restrict

      point :location

      Integer :radius, null: false
      jsonb :wifi_bssids, default: Sequel.pg_jsonb([])

      DateTime :created_at, default: Sequel::CURRENT_TIMESTAMP
      DateTime :updated_at
      DateTime :deleted_at
    end
  end
end
