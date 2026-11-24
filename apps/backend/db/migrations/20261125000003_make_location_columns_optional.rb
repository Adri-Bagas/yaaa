# Location verification is not built yet, so TU can add venues and rooms without coordinates.
Sequel.migration do
  up do
    alter_table(:venues) do
      set_column_allow_null :location
      set_column_allow_null :radius
    end
    alter_table(:rooms) do
      set_column_allow_null :radius
    end
  end

  # Rows saved without coordinates get placeholder values so the old NOT NULL constraints can return
  down do
    self[:rooms].where(radius: nil).update(radius: 0)
    self[:venues].where(radius: nil).update(radius: 0)
    run "UPDATE venues SET location = point(0, 0) WHERE location IS NULL"
    alter_table(:rooms) { set_column_not_null :radius }
    alter_table(:venues) do
      set_column_not_null :radius
      set_column_not_null :location
    end
  end
end
