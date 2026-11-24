# Append-only log of every status a teacher changes (PRODUCT.md principle 4).
# A trigger refuses UPDATE and DELETE so the trail cannot be rewritten.
Sequel.migration do
  up do
    create_table(:attendance_corrections) do
      primary_key :id

      foreign_key :attendance_id, :attendances, null: false, on_delete: :restrict
      column :from_status, :attendance_status # NULL means the student had not checked in yet
      column :to_status, :attendance_status, null: false
      String :reason, null: false
      foreign_key :corrected_by, :users, null: false, on_delete: :restrict
      foreign_key :request_attendance_id, :request_attendances # set when an approved request changed the status

      DateTime :created_at, null: false, default: Sequel::CURRENT_TIMESTAMP

      index :attendance_id
      constraint(:reason_not_blank) { Sequel.function(:length, Sequel.function(:btrim, :reason)) > 0 }
    end

    run <<~SQL
      CREATE FUNCTION attendance_corrections_append_only() RETURNS trigger AS $$
      BEGIN
        RAISE EXCEPTION 'attendance_corrections is append-only';
      END;
      $$ LANGUAGE plpgsql;

      CREATE TRIGGER attendance_corrections_append_only
        BEFORE UPDATE OR DELETE ON attendance_corrections
        FOR EACH ROW EXECUTE FUNCTION attendance_corrections_append_only();
    SQL
  end

  down do
    drop_table :attendance_corrections
    run 'DROP FUNCTION IF EXISTS attendance_corrections_append_only()'
  end
end
