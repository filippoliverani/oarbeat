# frozen_string_literal: true

class CreateJiraIdentities < ActiveRecord::Migration[8.1]
  def change
    create_table :jira_identities do |t|
      t.string :account_id, null: false
      t.string :display_name
      t.string :github_login

      t.timestamps
    end
    add_index :jira_identities, :account_id, unique: true
    add_index :jira_identities, :github_login
  end
end
