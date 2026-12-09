# frozen_string_literal: true

class CreatePrReviews < ActiveRecord::Migration[8.1]
  def change
    create_table :pr_reviews do |t|
      t.string :external_id, null: false
      t.references :pull_request, null: false, foreign_key: true
      t.string :reviewer
      t.string :state
      t.string :commit_sha
      t.datetime :submitted_at

      t.timestamps
    end
    add_index :pr_reviews, :external_id, unique: true
    add_index :pr_reviews, :reviewer
    add_index :pr_reviews, :submitted_at
  end
end
