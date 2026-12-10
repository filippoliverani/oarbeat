# frozen_string_literal: true

class CreateAttributionRules < ActiveRecord::Migration[8.1]
  def change
    create_table :attribution_rules do |t|
      t.string :matcher, null: false
      t.string :pattern, null: false
      t.integer :attribution, null: false
      t.integer :position, null: false, default: 0

      t.timestamps
    end
  end
end
