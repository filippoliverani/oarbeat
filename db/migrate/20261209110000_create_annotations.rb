# frozen_string_literal: true

class CreateAnnotations < ActiveRecord::Migration[8.1]
  def change
    create_table :annotations do |t|
      t.date :occurred_on, null: false
      t.string :label, null: false
      t.text :note

      t.timestamps
    end
    add_index :annotations, :occurred_on
  end
end
