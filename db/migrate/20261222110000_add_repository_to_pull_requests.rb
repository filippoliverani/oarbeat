# frozen_string_literal: true

class AddRepositoryToPullRequests < ActiveRecord::Migration[8.1]
  def up
    add_column :pull_requests, :repository, :string

    execute <<~SQL.squish
      UPDATE pull_requests SET
        repository = (SELECT NULLIF(TRIM(settings->>'repo'), '') FROM provider_connections WHERE provider = 'github')
      WHERE repository IS NULL
    SQL
  end

  def down
    remove_column :pull_requests, :repository
  end
end
