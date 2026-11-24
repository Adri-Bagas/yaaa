# Roles the app checks by name. Student and teacher access also follows from the students/teachers rows;
# "admin" (TU) only comes from this table or a staffs row.
Sequel.migration do
  up do
    alter_table(:roles) { add_unique_constraint :name }
    %w[admin teacher student].each do |name|
      self[:roles].insert_conflict.insert(name: name)
    end
    # Drop exact duplicates before the constraint so existing databases migrate cleanly
    run <<~SQL
      DELETE FROM user_roles a USING user_roles b
      WHERE a.ctid < b.ctid AND a.user_id = b.user_id AND a.role_id = b.role_id
    SQL
    alter_table(:user_roles) { add_unique_constraint %i[user_id role_id] }
  end

  down do
    alter_table(:user_roles) { drop_constraint :user_roles_user_id_role_id_key }
    alter_table(:roles) { drop_constraint :roles_name_key }
  end
end
