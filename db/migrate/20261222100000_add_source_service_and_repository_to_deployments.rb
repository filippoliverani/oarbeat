# frozen_string_literal: true

class AddSourceServiceAndRepositoryToDeployments < ActiveRecord::Migration[8.1]
  def up
    change_table :deployments, bulk: true do |t|
      t.string :source
      t.string :service
      t.string :repository
    end

    execute <<~SQL.squish
      UPDATE deployments SET
        source = 'heroku',
        service = (SELECT NULLIF(TRIM(settings->>'app_name'), '') FROM provider_connections WHERE provider = 'heroku'),
        repository = (SELECT NULLIF(TRIM(settings->>'repo'), '') FROM provider_connections WHERE provider = 'github')
      WHERE source IS NULL
    SQL
    execute "UPDATE provider_connections SET settings = settings - 'environment' WHERE provider = 'heroku'"
  end

  def down
    change_table :deployments, bulk: true do |t|
      t.remove :source, :service, :repository
    end
  end
end
