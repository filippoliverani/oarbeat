# frozen_string_literal: true

require 'test_helper'

module Metrics
  class UnlinkedPullRequestsTest < ActiveSupport::TestCase
    test 'the share is merged pull requests with no issue key over all merged in the range' do
      merged(1, Time.utc(2026, 12, 2), key: nil)
      merged(2, Time.utc(2026, 12, 3), key: 'OAR-1')
      merged(3, Time.utc(2026, 12, 4), key: 'OAR-2')
      merged(4, Time.utc(2026, 12, 5), key: nil)
      merged(5, Time.utc(2026, 11, 20), key: nil)
      PullRequest.create!(external_id: 'pr-6', number: 6, author: 'carol', state: 'open')

      result = unlinked.call

      assert_equal [4, 2], [result.count, result.unlinked_count]
      assert_in_delta 50.0, result.percent
    end

    test "the split counts each attribution's pull requests with no issue" do
      merged(1, Time.utc(2026, 12, 2), key: nil, attribution: :human)
      merged(2, Time.utc(2026, 12, 2), key: 'OAR-1', attribution: :human)
      merged(3, Time.utc(2026, 12, 3), key: nil, attribution: :agent)

      result = unlinked.call

      assert_equal({ 'unknown' => [0, 0], 'human' => [1, 2], 'ai_assisted' => [0, 0], 'agent' => [1, 1] },
                   result.by_attribution)
    end

    test 'a week with no merged pull request has no value' do
      merged(1, Time.utc(2026, 12, 2), key: nil)

      result = unlinked.call(granularity: :week)

      assert_equal({ Date.new(2026, 11, 30) => 100.0, Date.new(2026, 12, 7) => nil }, result.series)
    end

    test "with contributors only, a bot's pull request is left out" do
      merged(1, Time.utc(2026, 12, 2), key: nil, author: 'dependabot[bot]')
      merged(2, Time.utc(2026, 12, 3), key: 'OAR-1')

      result = unlinked(pull_requests: PullRequest.by_contributors).call

      assert_equal [1, 0], [result.count, result.unlinked_count]
    end

    private

    def unlinked(**)
      UnlinkedPullRequests.new(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 13), **)
    end

    def merged(number, merged_at, key:, attribution: :human, author: 'carol')
      PullRequest.create!(external_id: "pr-#{number}", number:, author:, attribution:, merged_at:,
                          state: 'merged', jira_issue_key: key)
    end
  end
end
