# frozen_string_literal: true

require 'test_helper'

module Metrics
  class MergeFrequencyTest < ActiveSupport::TestCase
    test 'merged PRs per contributor per week leave bot PRs out' do
      (1..4).each { merged(it, Time.utc(2026, 12, 1 + it), author: 'alice') }
      (5..6).each { merged(it, Time.utc(2026, 12, it), author: 'bob') }
      (7..9).each { merged(it, Time.utc(2026, 12, it), author: 'dependabot[bot]') }
      merged(10, Time.utc(2026, 11, 20), author: 'alice')

      result = merge_frequency.call

      assert_equal [6, 2, 1.5], [result.merged_count, result.contributor_count, result.per_contributor_per_week]
    end

    test 'with no merged PRs in the range the frequency is nil' do
      result = merge_frequency.call

      assert_equal [0, 0, nil], [result.merged_count, result.contributor_count, result.per_contributor_per_week]
    end

    private

    def merge_frequency
      MergeFrequency.new(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 14))
    end

    def merged(number, merged_at, author:)
      PullRequest.create!(external_id: "pr-#{number}", number:, author:, merged_at:, state: 'merged')
    end
  end
end
