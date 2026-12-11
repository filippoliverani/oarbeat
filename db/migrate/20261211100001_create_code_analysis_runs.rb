# frozen_string_literal: true

class CreateCodeAnalysisRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :code_analysis_runs do |t|
      t.string :repository, null: false
      t.string :commit_sha, null: false
      t.integer :files_count, null: false, default: 0
      t.integer :smells_count, null: false, default: 0
      t.integer :duplication_smells_count, null: false, default: 0
      t.integer :debt_minutes, null: false, default: 0
      t.integer :complexity, null: false, default: 0
      t.integer :lines, null: false, default: 0
      t.datetime :analyzed_at, null: false

      t.timestamps
    end
    add_index :code_analysis_runs, %i[repository commit_sha], unique: true
    add_index :code_analysis_runs, %i[repository analyzed_at]
  end
end
