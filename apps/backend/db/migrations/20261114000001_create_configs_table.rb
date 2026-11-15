Sequel.migration do
  change do
    create_table(:configs) do
      primary_key :id
      String :name, null: false
      String :value, null: false
      String :description
      String :type, null: false, default: 'general'
      DateTime :updated_at

      unique %i[name type]
    end
  end
end
