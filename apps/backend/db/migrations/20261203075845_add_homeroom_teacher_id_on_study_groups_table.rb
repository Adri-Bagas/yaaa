Sequel.migration do
  up do
    alter_table(:study_groups) do
      add_foreign_key :homeroom_teacher_id, :teachers, on_delete: :set_null
      add_index :homeroom_teacher_id
    end
  end

  down do
    alter_table(:study_groups) do
      drop_index :homeroom_teacher_id
      drop_column :homeroom_teacher_id
    end
  end
end
