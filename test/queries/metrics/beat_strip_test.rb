# frozen_string_literal: true

require 'test_helper'

module Metrics
  class BeatStripTest < ActiveSupport::TestCase
    test 'places each deploy on the range and marks rollbacks' do
      rollback = deploy('rel-1', at: Time.utc(2026, 12, 1), is_rollback: true)
      shipped = deploy('rel-2', at: Time.utc(2026, 12, 6))
      ship_pull_request(1, deployment: shipped)
      ship_pull_request(2, deployment: shipped)
      Commit.create!(sha: 'not-a-merge', deployment: shipped)

      result = beat_strip.call

      # 10-day range: the start of day 6 is 5 days in, x = 5 / 10 = 0.5
      assert_equal [:ticks, 2], [result.mode, result.deploy_count]
      assert_equal([[rollback.id, 0.0, :rollback, 0], [shipped.id, 0.5, :deploy, 2]],
                   result.ticks.map { [it.deployment_id, it.x, it.kind, it.pr_count] })
    end

    test 'switches to per-day columns past 150 deploys' do
      151.times { |index| deploy("rel-#{index}", at: Time.utc(2026, 12, index < 100 ? 1 : 2, 12)) }

      result = beat_strip.call

      assert_equal [:columns, [], 151], [result.mode, result.ticks, result.deploy_count]
      assert_equal [100, 51, 0, 0, 0, 0, 0, 0, 0, 0], result.columns.values
      assert_equal Date.new(2026, 12, 1), result.columns.keys.first
    end

    private

    def beat_strip
      BeatStrip.new(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 10))
    end

    def deploy(external_id, at:, is_rollback: false)
      Deployment.create!(external_id:, deployed_at: at, status: 'succeeded', is_rollback:)
    end

    def ship_pull_request(number, deployment:)
      Commit.create!(sha: "merge-#{number}", deployment:)
      PullRequest.create!(external_id: "pr-#{number}", number:, merge_commit_sha: "merge-#{number}")
    end
  end
end
