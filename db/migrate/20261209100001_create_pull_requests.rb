# frozen_string_literal: true

class CreatePullRequests < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/AbcSize -- one create_table listing the table's columns and indexes
    create_table :pull_requests do |t|
      t.string :external_id, null: false
      t.integer :number
      t.string :title
      t.string :author
      t.string :state
      t.string :head_branch
      t.string :merge_commit_sha
      t.integer :additions
      t.integer :deletions
      t.integer :changed_files
      t.boolean :draft, null: false, default: false
      t.integer :review_cycles, null: false, default: 0
      t.string :jira_issue_key
      t.integer :attribution, null: false, default: 0
      t.datetime :opened_at
      t.datetime :first_reviewed_at
      t.datetime :first_commit_at
      t.datetime :merged_at

      t.timestamps
    end
    add_index :pull_requests, :external_id, unique: true
    add_index :pull_requests, :number
    add_index :pull_requests, :author
    add_index :pull_requests, :merge_commit_sha
    add_index :pull_requests, :jira_issue_key
    add_index :pull_requests, :merged_at
  end
end
