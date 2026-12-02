Sequel.migration do
  change do
    create_table(:venues) do
      primary_key :id

      String :name, null: false

      point :location, null: false

      Integer :radius, null: false
      jsonb :wifi_bssids, null: false, default: Sequel.pg_jsonb([])

      DateTime :created_at, default: Sequel::CURRENT_TIMESTAMP
      DateTime :updated_at
      DateTime :deleted_at
    end
  end
end
