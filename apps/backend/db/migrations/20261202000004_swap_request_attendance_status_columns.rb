Sequel.migration do
  up do
    # Preserve existing values while swapping the meaning of the two columns.
    alter_table(:request_attendances) do
      rename_column :request_status, :legacy_request_status
      rename_column :status, :legacy_review_status
    end

    alter_table(:request_attendances) do
      add_column :request_status, :request_attendance_status, null: false, default: 'on_review'
      add_column :status, :attendance_status, null: false, default: 'present'
    end

    # request_status = review workflow, status = requested attendance state.
    from(:request_attendances).update(
      request_status: Sequel[:legacy_review_status],
      status: Sequel[:legacy_request_status]
    )

    alter_table(:request_attendances) do
      set_column_default :request_status, nil
      set_column_default :status, nil
      drop_column :legacy_request_status
      drop_column :legacy_review_status
    end
  end

  down do
    alter_table(:request_attendances) do
      rename_column :request_status, :legacy_review_status
      rename_column :status, :legacy_attendance_status
    end

    alter_table(:request_attendances) do
      add_column :request_status, :attendance_status, null: false, default: 'present'
      add_column :status, :request_attendance_status, null: false, default: 'on_review'
    end

    from(:request_attendances).update(
      request_status: Sequel[:legacy_attendance_status],
      status: Sequel[:legacy_review_status]
    )

    alter_table(:request_attendances) do
      set_column_default :request_status, nil
      set_column_default :status, nil
      drop_column :legacy_attendance_status
      drop_column :legacy_review_status
    end
  end
end
