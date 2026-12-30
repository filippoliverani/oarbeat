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

    test "marks a failed deploy and draws a band from an incident's trigger to its resolution" do
      failed = deploy('rel-1', at: Time.utc(2026, 12, 2))
      deploy('rel-2', at: Time.utc(2026, 12, 6))
      resolved = Incident.create!(external_id: 'mon-1:a', triggered_at: Time.utc(2026, 12, 3),
                                  resolved_at: Time.utc(2026, 12, 4), deployment: failed)
      still_open = Incident.create!(external_id: 'mon-2:a', triggered_at: Time.utc(2026, 12, 8))

      result = beat_strip.call

      # 10-day range: Dec 2 is 1 day in (0.1); the band runs from Dec 3 (0.2) to Dec 4 (0.3)
      assert_equal([[:failed, 0.1], [:deploy, 0.5]], result.ticks.map { [it.kind, it.x] })
      assert_equal([[resolved.id, 0.2, 0.3, false], [still_open.id, 0.7, 1.0, true]],
                   result.bands.map { [it.incident_id, it.x_start.round(3), it.x_end.round(3), it.open?] })
      assert_equal [1, 2], [result.failed_count, result.incident_count]
    end

    test 'draws the band of an incident resolved after the range to the edge' do
      resolved_later = Incident.create!(external_id: 'mon-1:a', triggered_at: Time.utc(2026, 12, 9),
                                        resolved_at: Time.utc(2026, 12, 15))

      result = beat_strip.call

      # 10-day range: Dec 9 is 8 days in (0.8); Dec 15 is past the end, so the band stops at 1.0
      assert_equal([[resolved_later.id, 0.8, 1.0, false]],
                   result.bands.map { [it.incident_id, it.x_start.round(3), it.x_end.round(3), it.open?] })
    end

    test 'draws the band of an incident open since before the range from the start and skips one that ended before' do
      Incident.create!(external_id: 'mon-1:a', triggered_at: Time.utc(2026, 11, 20),
                       resolved_at: Time.utc(2026, 11, 21))
      open_before = Incident.create!(external_id: 'mon-2:a', triggered_at: Time.utc(2026, 11, 28))

      result = beat_strip.call

      # 10-day range: Nov 28 is before Dec 1, so the band starts at 0.0 and, still open, runs to 1.0
      assert_equal([[open_before.id, 0.0, 1.0, true]],
                   result.bands.map { [it.incident_id, it.x_start.round(3), it.x_end.round(3), it.open?] })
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
