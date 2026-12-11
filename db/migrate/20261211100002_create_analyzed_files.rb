# frozen_string_literal: true

class CreateAnalyzedFiles < ActiveRecord::Migration[8.1]
  def change
    create_table :analyzed_files do |t|
      t.string :repository, null: false
      t.string :path, null: false
      t.integer :complexity
      t.integer :lines
      t.integer :smells, null: false, default: 0
      t.integer :debt_minutes, null: false, default: 0

      t.timestamps
    end
    add_index :analyzed_files, %i[repository path], unique: true
  end
end
