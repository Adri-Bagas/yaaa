Sequel.migration do
  up do
    alter_table(:schedules) do
      drop_constraint(:schedules_check)
      add_constraint(:schedules_time_order_check) { start_time < end_time }
    end
  end

  down do
    alter_table(:schedules) do
      drop_constraint(:schedules_time_order_check)
    end
  end
end
