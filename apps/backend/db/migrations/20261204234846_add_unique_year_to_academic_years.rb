Sequel.migration do
  up do
    alter_table(:academic_years) do
      add_index :year, unique: true, name: :academic_years_year_unique
    end
  end

  down do
    alter_table(:academic_years) do
      drop_index :year, name: :academic_years_year_unique
    end
  end
end
