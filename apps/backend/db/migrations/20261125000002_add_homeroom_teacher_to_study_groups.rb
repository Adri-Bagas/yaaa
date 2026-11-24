# The wali kelas of a study group. One teacher per group; a teacher may be wali of more than one group.
Sequel.migration do
  change do
    alter_table(:study_groups) do
      add_foreign_key :homeroom_teacher_id, :teachers, on_delete: :set_null
      add_index :homeroom_teacher_id
    end
  end
end
