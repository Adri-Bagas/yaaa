Sequel.migration do
  up do
    # An attendance without a student or schedule cannot be uniquely identified.
    from(:attendances).where(student_id: nil).or(schedule_id: nil).delete

    alter_table(:attendances) do
      set_column_not_null :student_id
      set_column_not_null :schedule_id
    end
  end

  down do
    alter_table(:attendances) do
      set_column_allow_null :student_id
      set_column_allow_null :schedule_id
    end
  end
end
