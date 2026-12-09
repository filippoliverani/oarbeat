# frozen_string_literal: true

class CreateCommits < ActiveRecord::Migration[8.1]
  def change
    create_table :commits do |t|
      t.string :sha, null: false
      t.references :pull_request, foreign_key: true
      t.references :deployment, foreign_key: true
      t.string :author
      t.text :message
      t.datetime :authored_at
      t.integer :attribution, null: false, default: 0

      t.timestamps
    end
    add_index :commits, :sha, unique: true
    add_index :commits, :authored_at
  end
end
