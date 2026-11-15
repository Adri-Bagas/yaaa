Sequel.migration do
  up do
    create_enum :request_attendance_status, %i[on_review accepted rejected cancelled]

    create_table(:request_attendances) do
      primary_key :id

      foreign_key :student_id, :students, on_delete: :restrict

      Date :start_date, null: false
      Date :end_date

      column :request_status, :attendance_status, null: false
      String :request_reason
      String :file_url

      column :status, :request_attendance_status, null: false

      String :reject_reason

      DateTime :closed_at
      foreign_key :closed_by, :users

      DateTime :created_at, default: Sequel::CURRENT_TIMESTAMP
      DateTime :updated_at
      DateTime :deleted_at
    end
  end

  down do
    drop_table :request_attendances
    drop_enum :request_attendance_status
  end
end
