Sequel.migration do
  up do
    alter_table(:attendances) do
      add_index %i[student_id schedule_id attendance_date],
                unique: true,
                name: :attendances_student_schedule_date_unique,
                where: { deleted_at: nil }
    end
  end

  down do
    alter_table(:attendances) do
      drop_index %i[student_id schedule_id attendance_date],
                 name: :attendances_student_schedule_date_unique
    end
  end
end
