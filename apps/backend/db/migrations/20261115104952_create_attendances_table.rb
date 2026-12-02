Sequel.migration do
  change do
    create_table(:attendances) do
      primary_key :id

      foreign_key :student_id, :students
      foreign_key :schedule_id, :schedules
      foreign_key :request_attendance_id, :request_attendances

      Date :attendance_date, null: false
      Time :check_in_time, time_only: true
      point :check_in_loc

      column :status, :attendance_status
      String :status_notes

      DateTime :created_at, default: Sequel::CURRENT_TIMESTAMP
      DateTime :updated_at
      DateTime :deleted_at
    end
  end
end
