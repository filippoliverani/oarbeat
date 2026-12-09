# frozen_string_literal: true

require 'test_helper'

module Metrics
  class ContributorMediansTest < ActiveSupport::TestCase
    test 'reports the median merged pull requests and reviews per active person and leaves bots out' do
      merged_pull_requests('alice', 2)
      merged_pull_requests('bob', 4)
      merged_pull_requests('carol', 9)
      merged_pull_requests('dependabot[bot]', 40)
      reviewed = PullRequest.find_by!(author: 'alice')
      review(reviewed, 'bob', count: 1)
      review(reviewed, 'carol', count: 3)
      review(reviewed, 'renovate[bot]', count: 20)

      result = ContributorMedians.new(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 7)).call

      # merged PRs 2, 4 and 9 (the bot's 40 left out): median 4 over 3 authors;
      # reviews 1 and 3 (the bot's 20 left out): median 2 over 2 reviewers
      assert_equal [4, 3, 2, 2], [result.pull_requests_merged, result.authors, result.reviews_given, result.reviewers]
    end

    private

    def merged_pull_requests(author, count)
      count.times do
        number = PullRequest.count + 1
        PullRequest.create!(external_id: "pr-#{number}", number:, author:, state: 'merged',
                            opened_at: Time.utc(2026, 12, 1, 10), merged_at: Time.utc(2026, 12, 2, 10))
      end
    end

    def review(pull_request, reviewer, count:)
      count.times do
        pull_request.pr_reviews.create!(external_id: "review-#{PrReview.count + 1}", reviewer:,
                                        submitted_at: Time.utc(2026, 12, 2, 11), state: 'approved')
      end
    end
  end
end
