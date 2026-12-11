# frozen_string_literal: true

class AddRoleFlagsToUsers < ActiveRecord::Migration[8.1]
  def up
    change_table :users, bulk: true do |t|
      t.boolean :steward, null: false, default: false
      t.boolean :admin, null: false, default: false
    end
    execute "UPDATE users SET steward = TRUE WHERE role = 'steward'"
  end

  def down
    execute "UPDATE users SET role = CASE WHEN steward THEN 'steward' ELSE 'member' END"
    change_table :users, bulk: true do |t|
      t.remove :steward, :admin
    end
  end
end
