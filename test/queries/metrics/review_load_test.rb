# frozen_string_literal: true

require 'test_helper'

module Metrics
  class ReviewLoadTest < ActiveSupport::TestCase
    test 'reports median time to first review, average review rounds over reviewed pull requests ' \
         'and reviews per reviewer' do
      first = pull_request(1, opened_at: Time.utc(2026, 12, 1, 10), first_reviewed_at: Time.utc(2026, 12, 1, 12),
                              review_cycles: 1)
      second = pull_request(2, opened_at: Time.utc(2026, 12, 2, 10), first_reviewed_at: Time.utc(2026, 12, 2, 16),
                               review_cycles: 2)
      pull_request(3, opened_at: Time.utc(2026, 12, 3, 10), state: 'closed')
      review(first, 'carol', at: Time.utc(2026, 12, 1, 12))
      review(second, 'carol', at: Time.utc(2026, 12, 2, 16))
      review(second, 'dave', at: Time.utc(2026, 12, 2, 17))

      result = review_load.call

      # first reviews after 2 h and 6 h: median 4 h; rounds 1 and 2 over the two reviewed: 1.5
      assert_equal [4.0, 1.5, 3, 2, 3], [result.median_hours_to_first_review, result.average_review_cycles,
                                         result.count, result.reviewed_count, result.review_count]
      assert_equal [['Reviewer 1', 2], ['Reviewer 2', 1]], result.reviews_by_reviewer
    end

    test 'counts open unreviewed pull requests as awaiting review, leaves drafts out ' \
         'and leaves both out of the median' do
      pull_request(1, opened_at: Time.utc(2026, 12, 1, 10), first_reviewed_at: Time.utc(2026, 12, 1, 12))
      pull_request(2, opened_at: Time.utc(2026, 12, 2, 10))
      pull_request(3, opened_at: Time.utc(2026, 12, 2, 11), draft: true)
      pull_request(4, opened_at: Time.utc(2026, 11, 2, 10))

      result = review_load.call

      assert_equal [2, 3, 1], [result.awaiting_review_count, result.count, result.reviewed_count]
      assert_in_delta 2.0, result.median_hours_to_first_review
    end

    test "counts a review in the range it was submitted in and leaves out reviews of one's own pull request" do
      older = pull_request(1, opened_at: Time.utc(2026, 11, 20, 10), author: 'alice')
      review(older, 'bob', at: Time.utc(2026, 12, 2, 10))
      review(older, 'alice', at: Time.utc(2026, 12, 2, 11))
      review(older, 'carol', at: Time.utc(2026, 11, 21, 10))

      result = review_load.call(named: true)

      assert_equal [[['bob', 1]], 1], [result.reviews_by_reviewer, result.review_count]
    end

    test 'numbers the reviewers by review count and returns their logins only when asked for names' do
      reviewed = pull_request(1, opened_at: Time.utc(2026, 12, 1, 10))
      review(reviewed, 'bob', at: Time.utc(2026, 12, 1, 11))
      3.times { review(reviewed, 'alice', at: Time.utc(2026, 12, 1, 12 + it)) }

      anonymous = review_load.call
      named = review_load.call(named: true)

      assert_equal [['Reviewer 1', 3], ['Reviewer 2', 1]], anonymous.reviews_by_reviewer
      assert_equal [['alice', 3], ['bob', 1]], named.reviews_by_reviewer
    end

    private

    def review_load
      ReviewLoad.new(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 7))
    end

    def pull_request(number, opened_at:, author: 'erin', state: 'open', **attributes)
      PullRequest.create!(external_id: "pr-#{number}", number:, opened_at:, author:, state:, **attributes)
    end

    def review(pull_request, reviewer, at:)
      pull_request.pr_reviews.create!(external_id: "review-#{PrReview.count + 1}", reviewer:, submitted_at: at,
                                      state: 'APPROVED')
    end
  end
end
