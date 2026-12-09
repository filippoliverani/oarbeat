# frozen_string_literal: true

class CreateIncidents < ActiveRecord::Migration[8.1]
  def change
    create_table :incidents do |t|
      t.string :external_id, null: false
      t.string :monitor_id
      t.string :monitor_name
      t.string :severity
      t.string :status
      t.datetime :triggered_at
      t.datetime :resolved_at
      t.references :deployment, foreign_key: true

      t.timestamps
    end
    add_index :incidents, :external_id, unique: true
    add_index :incidents, :monitor_id
    add_index :incidents, :triggered_at
  end
end
