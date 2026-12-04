# frozen_string_literal: true

class CreateProviderEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :provider_events do |t|
      t.string :provider, null: false
      t.string :event_type, null: false
      t.string :external_id, null: false
      t.jsonb :payload, null: false
      t.datetime :occurred_at, null: false
      t.datetime :processed_at
      t.text :error_message

      t.timestamps
    end
    add_index :provider_events, %i[provider external_id], unique: true
    add_index :provider_events, %i[provider processed_at]
    add_index :provider_events, :created_at
  end
end
