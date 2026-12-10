# frozen_string_literal: true

require 'test_helper'

module Metrics
  class AttributionShareTest < ActiveSupport::TestCase
    test 'counts merged pull requests per attribution and reports zero for attributions with none' do
      merged(1, :human, Time.utc(2026, 12, 1))
      merged(2, :human, Time.utc(2026, 12, 8))
      merged(3, :agent, Time.utc(2026, 12, 8))
      PullRequest.create!(external_id: 'pr-4', number: 4, attribution: :ai_assisted, state: 'open')

      result = AttributionShare.new(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 13),
                                    attribution: 'agent').call

      assert_equal({ 'unknown' => 0, 'human' => 2, 'ai_assisted' => 0, 'agent' => 1 }, result.counts)
      assert_equal 3, result.total
      assert_equal({ Date.new(2026, 11, 30) => 1, Date.new(2026, 12, 7) => 1 }, result.series['human'])
    end

    private

    def merged(number, attribution, merged_at)
      PullRequest.create!(external_id: "pr-#{number}", number:, attribution:, merged_at:)
    end
  end
end
