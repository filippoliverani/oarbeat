# frozen_string_literal: true

class CreateIssues < ActiveRecord::Migration[8.1]
  def change
    create_table :issues do |t|
      t.string :external_id, null: false
      t.string :issue_type
      t.string :status
      t.string :title
      t.string :assignee
      t.string :assignee_account_id
      t.datetime :started_at
      t.datetime :completed_at

      t.timestamps
    end
    add_index :issues, :external_id, unique: true
    add_index :issues, :assignee_account_id
  end
end
