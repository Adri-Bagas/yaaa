Sequel.migration do
  change do
    create_table(:schedules) do
      primary_key :id

      foreign_key :study_group_id, :study_groups, null: false, on_delete: :restrict
      foreign_key :room_id, :rooms, null: false, on_delete: :restrict
      foreign_key :subject_id, :subjects, null: false, on_delete: :restrict
      foreign_key :teacher_id, :teachers, null: false, on_delete: :restrict

      column :day_of_week, :smallint, null: false

      Time :start_time, null: false, only_time: true
      Time :end_time, null: false, only_time: true

      DateTime :created_at, default: Sequel::CURRENT_TIMESTAMP
      DateTime :updated_at
      DateTime :deleted_at

      check :start_time < :end_time
      check day_of_week: 0..7
    end
  end
end
