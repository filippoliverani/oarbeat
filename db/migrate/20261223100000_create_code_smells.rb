# frozen_string_literal: true

class CreateCodeSmells < ActiveRecord::Migration[8.1]
  def change
    create_table :code_smells do |t|
      t.references :code_analysis_run, null: false, foreign_key: { on_delete: :cascade }
      t.string :path, null: false
      t.integer :start_line, null: false
      t.integer :end_line, null: false
      t.string :rule, null: false
      t.string :category, null: false
      t.integer :debt_minutes, null: false
      t.text :message, null: false

      t.timestamps
    end
  end
end
