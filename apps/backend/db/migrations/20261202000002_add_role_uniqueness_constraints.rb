Sequel.migration do
  up do
    alter_table(:roles) do
      add_index :name, unique: true, name: :roles_name_unique
    end

    alter_table(:user_roles) do
      add_index %i[user_id role_id], unique: true, name: :user_roles_user_id_role_id_unique
    end
  end

  down do
    alter_table(:roles) do
      drop_index :name, name: :roles_name_unique
    end

    alter_table(:user_roles) do
      drop_index %i[user_id role_id], name: :user_roles_user_id_role_id_unique
    end
  end
end
