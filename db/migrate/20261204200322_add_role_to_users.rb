# frozen_string_literal: true

class AddRoleToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :role, :string, null: false, default: 'member'
    add_check_constraint :users, "role IN ('member', 'steward')", name: 'users_role_check'
  end
end
