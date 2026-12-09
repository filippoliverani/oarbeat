# frozen_string_literal: true

require 'test_helper'

module Metrics
  class PrSizeTest < ActiveSupport::TestCase
    test 'reports median size, the count over the threshold and a histogram on the fixed bins' do
      merged_pull_request(1, additions: 30, deletions: 20, changed_files: 1)
      merged_pull_request(2, additions: 51, deletions: 0, changed_files: 2)
      merged_pull_request(3, additions: 300, deletions: 100, changed_files: 3)
      merged_pull_request(4, additions: 401, deletions: 0, changed_files: 8)
      merged_pull_request(5, additions: 1000, deletions: 500, changed_files: 40)
      merged_pull_request(6, additions: 10, deletions: 0, changed_files: 1, merged_at: Time.utc(2026, 11, 20))

      result = PrSize.new(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 7)).call(threshold: 400)

      # LOC 50, 51, 400, 401, 1500: median 400, over 400 are 401 and 1500; median files of 1, 2, 3, 8, 40 is 3
      assert_equal [5, 400, 3, 2], [result.count, result.median_loc, result.median_changed_files,
                                    result.over_threshold_count]
      assert_equal({ '0–50' => 1, '51–200' => 1, '201–400' => 1, '401–1000' => 1, 'Over 1000' => 1 },
                   result.histogram)
    end

    private

    def merged_pull_request(number, merged_at: Time.utc(2026, 12, 2, 10), **sizes)
      PullRequest.create!(external_id: "pr-#{number}", number:, opened_at: merged_at - 1.day, merged_at:, **sizes)
    end
  end
end
