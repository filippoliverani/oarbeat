# frozen_string_literal: true

class AddHeadShaToPullRequests < ActiveRecord::Migration[8.1]
  def change
    change_table :pull_requests, bulk: true do |t|
      t.string :head_sha
      t.datetime :head_pushed_at
      t.index :head_sha
    end
  end
end
