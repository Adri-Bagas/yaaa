Sequel.migration do
  up do
    # Venues are a name-only catalogue now; the room owns the geofence.
    alter_table(:venues) do
      set_column_allow_null :location
      set_column_allow_null :radius
      add_index :name, unique: true, name: :venues_name_unique, where: { deleted_at: nil }
    end

    alter_table(:rooms) do
      add_index %i[name venue_id], unique: true,
                                   name: :rooms_name_venue_id_unique,
                                   where: { deleted_at: nil }
    end

    alter_table(:subjects) do
      add_index %i[name grade_level], unique: true,
                                      name: :subjects_name_grade_level_unique,
                                      where: { deleted_at: nil }
    end
  end

  down do
    alter_table(:subjects) do
      drop_index %i[name grade_level], name: :subjects_name_grade_level_unique
    end

    alter_table(:rooms) do
      drop_index %i[name venue_id], name: :rooms_name_venue_id_unique
    end

    alter_table(:venues) do
      drop_index :name, name: :venues_name_unique
      set_column_not_null :location
      set_column_not_null :radius
    end
  end
end
