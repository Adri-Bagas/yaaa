Sequel.migration do
  change do
    create_table(:roles) do
      primary_key :id
      String :name, null: false
    end
  end
end
