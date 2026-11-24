Sequel.migration do
  up do
    alter_table(:attendances) do
      add_unique_constraint %i[student_id schedule_id attendance_date]
    end
  end

  # Written out because add_unique_constraint cannot be reversed automatically (db:fresh needs it)
  down do
    alter_table(:attendances) do
      drop_constraint :attendances_student_id_schedule_id_attendance_date_key
    end
  end
end
