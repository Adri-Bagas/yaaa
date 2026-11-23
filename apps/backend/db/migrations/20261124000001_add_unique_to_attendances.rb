Sequel.migration do
  change do
    alter_table(:attendances) do
      add_unique_constraint %i[student_id schedule_id attendance_date]
    end
  end
end
