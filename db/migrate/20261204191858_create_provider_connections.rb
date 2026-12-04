# frozen_string_literal: true

class CreateProviderConnections < ActiveRecord::Migration[8.1]
  def change
    create_table :provider_connections do |t|
      t.string :provider, null: false
      t.boolean :enabled, null: false, default: false
      t.text :credentials
      t.jsonb :settings, null: false, default: {}
      t.datetime :last_synced_at
      t.text :last_sync_error
      t.datetime :last_sync_error_at
      t.datetime :backfill_started_at

      t.timestamps
    end
    add_index :provider_connections, :provider, unique: true
  end
end
