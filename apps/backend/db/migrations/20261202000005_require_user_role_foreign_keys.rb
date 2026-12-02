Sequel.migration do
  up do
    # A role assignment without a user or role is not meaningful.
    from(:user_roles).where(user_id: nil).or(role_id: nil).delete

    alter_table(:user_roles) do
      set_column_not_null :user_id
      set_column_not_null :role_id
    end
  end

  down do
    alter_table(:user_roles) do
      set_column_allow_null :user_id
      set_column_allow_null :role_id
    end
  end
end
