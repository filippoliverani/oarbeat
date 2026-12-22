# frozen_string_literal: true

require 'test_helper'

module Metrics
  class LeadTimeForChangesTest < ActiveSupport::TestCase
    test 'measures from the first commit to the deploy that shipped the merge commit' do
      shipped_pull_request(1, first_commit_at: Time.utc(2026, 12, 1, 10), deployed_at: Time.utc(2026, 12, 2, 16))
      shipped_pull_request(2, first_commit_at: Time.utc(2026, 12, 2, 8), deployed_at: Time.utc(2026, 12, 3, 8))

      result = lead_time.call

      # 30 h and 24 h: p50 = 27, p90 = 24 + 0.9 * 6 = 29.4, all in the week of Monday 2026-11-30
      assert_equal [2, 27.0, 29.4], [result.count, result.p50_hours.round(6), result.p90_hours.round(6)]
      first_week = result.series.fetch(Date.new(2026, 11, 30))

      assert_equal({ p50: 27.0, p90: 29.4 }, first_week.transform_values { it.round(6) })
      assert_equal({ p50: nil, p90: nil }, result.series.fetch(Date.new(2026, 12, 7)))
    end

    test 'puts a deploy on its day in the configured time zone' do
      Time.use_zone('America/Los_Angeles') do
        shipped_pull_request(1, first_commit_at: Time.utc(2026, 12, 1, 23), deployed_at: Time.utc(2026, 12, 2, 3))

        series = lead_time.call(granularity: :day).series

        # 03:00 UTC on Dec 2 is 19:00 on Dec 1 in Los Angeles
        assert_equal [4.0, nil], series.values_at(Date.new(2026, 12, 1), Date.new(2026, 12, 2)).pluck(:p50)
      end
    end

    test 'falls back to opened_at when the pull request has no first commit' do
      shipped_pull_request(1, first_commit_at: nil, opened_at: Time.utc(2026, 12, 1, 10),
                              deployed_at: Time.utc(2026, 12, 1, 16))

      result = lead_time.call

      assert_in_delta 6.0, result.p50_hours
    end

    test 'counts merged pull requests with no deploy as undeployed and leaves them out of the percentiles' do
      shipped_pull_request(1, first_commit_at: Time.utc(2026, 12, 1, 10), deployed_at: Time.utc(2026, 12, 1, 14))
      PullRequest.create!(external_id: 'pr-2', number: 2, opened_at: Time.utc(2026, 12, 1, 9),
                          first_commit_at: Time.utc(2026, 12, 1, 9), merged_at: Time.utc(2026, 12, 2, 9),
                          merge_commit_sha: 'unshipped')

      result = lead_time.call

      assert_equal [1, 1], [result.count, result.undeployed_count]
      assert_in_delta 4.0, result.p50_hours
    end

    test 'returns nil percentiles with no data' do
      result = lead_time.call

      assert_equal [0, nil, nil], [result.count, result.p50_hours, result.p90_hours]
    end

    test 'applies the attribution filter' do
      shipped_pull_request(1, first_commit_at: Time.utc(2026, 12, 1, 10), deployed_at: Time.utc(2026, 12, 1, 12),
                              attribution: :human)
      shipped_pull_request(2, first_commit_at: Time.utc(2026, 12, 1, 10), deployed_at: Time.utc(2026, 12, 1, 20),
                              attribution: :agent)

      result = lead_time(attribution: 'agent').call

      assert_equal 1, result.count
      assert_in_delta 10.0, result.p50_hours
    end

    test 'applies the author scope' do
      shipped_pull_request(1, first_commit_at: Time.utc(2026, 12, 1, 10), deployed_at: Time.utc(2026, 12, 1, 12),
                              author: 'alice')
      shipped_pull_request(2, first_commit_at: Time.utc(2026, 12, 1, 10), deployed_at: Time.utc(2026, 12, 1, 20),
                              author: 'bob')

      result = lead_time(author: 'alice').call

      assert_equal 1, result.count
      assert_in_delta 2.0, result.p50_hours
    end

    test 'lead time counts only the pull requests of the filtered repository' do
      shipped_pull_request(1, first_commit_at: Time.utc(2026, 12, 1, 10), deployed_at: Time.utc(2026, 12, 1, 12),
                              repository: 'acme/api')
      shipped_pull_request(2, first_commit_at: Time.utc(2026, 12, 1, 10), deployed_at: Time.utc(2026, 12, 1, 20),
                              repository: 'acme/shop')

      result = lead_time(repository: 'acme/api').call

      assert_equal 1, result.count
      assert_in_delta 2.0, result.p50_hours
    end

    private

    def lead_time(**scope)
      LeadTimeForChanges.new(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 7), **scope)
    end

    def shipped_pull_request(number, first_commit_at:, deployed_at:, opened_at: first_commit_at, **attributes)
      deployment = Deployment.create!(external_id: "rel-#{number}", deployed_at:, status: 'succeeded')
      Commit.create!(sha: "merge-#{number}", deployment:)
      PullRequest.create!(external_id: "pr-#{number}", number:, opened_at:, first_commit_at:,
                          merged_at: deployed_at - 1.hour, merge_commit_sha: "merge-#{number}", **attributes)
    end
  end
end
