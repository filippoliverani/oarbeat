# frozen_string_literal: true

class CreateIssueStatusChanges < ActiveRecord::Migration[8.1]
  def change
    create_table :issue_status_changes do |t|
      t.references :issue, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :external_id, null: false
      t.string :from_status
      t.string :to_status, null: false
      t.datetime :changed_at, null: false

      t.timestamps
    end
    add_index :issue_status_changes, %i[issue_id external_id], unique: true
    add_index :issue_status_changes, %i[issue_id changed_at]
  end
end
