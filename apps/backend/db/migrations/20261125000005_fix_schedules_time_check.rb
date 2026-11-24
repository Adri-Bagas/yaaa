# The original `check :start_time < :end_time` compared two Ruby symbols, so Postgres got CHECK (false)
# and refused every schedule. Replace it with the intended comparison.
Sequel.migration do
  up do
    run 'ALTER TABLE schedules DROP CONSTRAINT IF EXISTS schedules_check'
    alter_table(:schedules) do
      add_constraint(:schedules_start_before_end) { start_time < end_time }
    end
  end

  down do
    alter_table(:schedules) { drop_constraint :schedules_start_before_end }
  end
end
