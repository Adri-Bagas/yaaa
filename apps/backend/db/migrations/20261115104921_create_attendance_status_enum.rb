Sequel.migration do
  up do
    create_enum :attendance_status, %i[present late excused sick absent]
  end

  down do
    drop_enum :attendance_status, if_exists: true
  end
end
