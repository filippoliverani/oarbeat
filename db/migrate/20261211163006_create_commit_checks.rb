# frozen_string_literal: true

class CreateCommitChecks < ActiveRecord::Migration[8.1]
  def change
    create_table :commit_checks do |t|
      t.string :sha, null: false
      t.string :kind, null: false
      t.string :name, null: false
      t.string :state, null: false
      t.string :external_id
      t.datetime :reported_at, null: false

      t.timestamps
    end
    add_index :commit_checks, %i[sha kind name], unique: true
  end
end
