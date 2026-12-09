# frozen_string_literal: true

class CreateDeployments < ActiveRecord::Migration[8.1]
  def change
    create_table :deployments do |t|
      t.string :external_id, null: false
      t.string :environment, null: false, default: 'production'
      t.integer :version
      t.string :commit_sha
      t.string :status
      t.boolean :is_rollback, null: false, default: false
      t.string :description
      t.datetime :deployed_at

      t.timestamps
    end
    add_index :deployments, :external_id, unique: true
    add_index :deployments, :commit_sha
    add_index :deployments, :deployed_at
  end
end
