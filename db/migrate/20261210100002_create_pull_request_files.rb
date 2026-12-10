# frozen_string_literal: true

class CreatePullRequestFiles < ActiveRecord::Migration[8.1]
  def change
    create_table :pull_request_files do |t|
      t.references :pull_request, null: false, foreign_key: true, index: false
      t.string :path, null: false
      t.integer :additions, null: false, default: 0
      t.integer :deletions, null: false, default: 0

      t.timestamps
    end
    add_index :pull_request_files, %i[pull_request_id path], unique: true
    add_index :pull_request_files, :path
  end
end
