Sequel.migration do
  up do
    create_table(:attendance_corrections) do
      primary_key :id

      foreign_key :attendance_id, :attendances, null: false, on_delete: :restrict
      column :from_status, :attendance_status
      column :to_status, :attendance_status, null: false
      String :reason, null: false
      foreign_key :corrected_by, :users, null: false, on_delete: :restrict
      foreign_key :request_attendance_id, :request_attendances, on_delete: :set_null

      DateTime :created_at, null: false, default: Sequel::CURRENT_TIMESTAMP

      index %i[attendance_id created_at]
      check Sequel.function(:length, Sequel.function(:btrim, :reason)) > 0
    end

    run <<~SQL
      CREATE FUNCTION prevent_attendance_corrections_mutation()
      RETURNS trigger AS $$
      BEGIN
        RAISE EXCEPTION 'attendance_corrections is append-only';
      END;
      $$ LANGUAGE plpgsql;

      CREATE TRIGGER attendance_corrections_append_only
      BEFORE UPDATE OR DELETE ON attendance_corrections
      FOR EACH ROW EXECUTE FUNCTION prevent_attendance_corrections_mutation();
    SQL
  end

  down do
    run 'DROP TRIGGER IF EXISTS attendance_corrections_append_only ON attendance_corrections'
    run 'DROP FUNCTION IF EXISTS prevent_attendance_corrections_mutation()'
    drop_table :attendance_corrections
  end
end
