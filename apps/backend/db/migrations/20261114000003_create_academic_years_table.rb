Sequel.migration do
  change do
    create_table(:academic_years) do
      primary_key :id
      String :year, null: false
      Boolean :is_active, default: false
    end
  end
end
