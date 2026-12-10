# frozen_string_literal: true

class AddLabelsToPullRequests < ActiveRecord::Migration[8.1]
  def change
    add_column :pull_requests, :labels, :jsonb, null: false, default: []
  end
end
