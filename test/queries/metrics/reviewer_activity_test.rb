# frozen_string_literal: true

require 'test_helper'

module Metrics
  class ReviewerActivityTest < ActiveSupport::TestCase
    test "measures first response from the pull request opening to the reviewer's first review on it" do
      opened = pull_request(1, opened_at: Time.utc(2026, 12, 1, 10))
      review(opened, 'alice', at: Time.utc(2026, 12, 1, 14))
      review(opened, 'alice', at: Time.utc(2026, 12, 2, 9))

      result = reviewer_activity(reviewer: 'alice').call

      # opened 10:00, first review 14:00: 4 h; the review next day is not a first response
      assert_equal [4.0, 1], [result.median_first_response_hours, result.first_response_count]
    end

    test "counts only the reviewer's own reviews when a reviewer is given and every counted review when none is" do
      first = pull_request(1, opened_at: Time.utc(2026, 12, 1, 10))
      second = pull_request(2, opened_at: Time.utc(2026, 12, 2, 10))
      review(first, 'alice', at: Time.utc(2026, 12, 1, 11))
      review(first, 'alice', at: Time.utc(2026, 12, 1, 15))
      review(second, 'bob', at: Time.utc(2026, 12, 2, 12))

      alice = reviewer_activity(reviewer: 'alice').call
      team = reviewer_activity.call

      # alice: 2 reviews on 1 PR, first after 1 h; team: 3 reviews on 2 PRs, first responses 1 h and 2 h
      assert_equal [2, 1, 1.0, 1], [alice.reviews_given, alice.pull_requests_reviewed,
                                    alice.median_first_response_hours, alice.first_response_count]
      assert_equal [3, 2, 1.5, 2], [team.reviews_given, team.pull_requests_reviewed,
                                    team.median_first_response_hours, team.first_response_count]
    end

    test "leaves out reviews of the reviewer's own pull requests" do
      own = pull_request(1, opened_at: Time.utc(2026, 12, 1, 10), author: 'alice')
      others = pull_request(2, opened_at: Time.utc(2026, 12, 1, 10), author: 'bob')
      review(own, 'alice', at: Time.utc(2026, 12, 1, 11))
      review(own, 'alice', at: Time.utc(2026, 12, 1, 12))
      review(others, 'alice', at: Time.utc(2026, 12, 1, 13))

      result = reviewer_activity(reviewer: 'alice').call

      # only the review of bob's PR counts: opened 10:00, reviewed 13:00
      assert_equal [1, 1, 3.0, 1], [result.reviews_given, result.pull_requests_reviewed,
                                    result.median_first_response_hours, result.first_response_count]
    end

    test 'reports the share of reviews that requested changes' do
      reviewed = pull_request(1, opened_at: Time.utc(2026, 12, 1, 10))
      review(reviewed, 'alice', at: Time.utc(2026, 12, 1, 11), state: 'changes_requested')
      review(reviewed, 'alice', at: Time.utc(2026, 12, 1, 12), state: 'commented')
      review(reviewed, 'alice', at: Time.utc(2026, 12, 1, 13))
      review(reviewed, 'bob', at: Time.utc(2026, 12, 1, 14))

      result = reviewer_activity.call

      # 1 of 4 reviews requested changes: 25%
      assert_in_delta 25.0, result.changes_requested_share
    end

    test 'a first response counts in the period of the first review, not of a later one' do
      returning = pull_request(1, opened_at: Time.utc(2026, 11, 25, 10))
      review(returning, 'alice', at: Time.utc(2026, 11, 26, 10))
      review(returning, 'alice', at: Time.utc(2026, 12, 2, 10))

      result = reviewer_activity(reviewer: 'alice').call

      # the first review falls before December 1: the review inside the range is counted, no first response is
      assert_equal [1, nil, 0], [result.reviews_given, result.median_first_response_hours,
                                 result.first_response_count]
    end

    private

    def reviewer_activity(reviewer: nil)
      ReviewerActivity.new(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 7), reviewer:)
    end

    def pull_request(number, opened_at:, author: 'erin')
      PullRequest.create!(external_id: "pr-#{number}", number:, opened_at:, author:, state: 'open')
    end

    def review(pull_request, reviewer, at:, state: 'approved')
      pull_request.pr_reviews.create!(external_id: "review-#{PrReview.count + 1}", reviewer:, submitted_at: at, state:)
    end
  end
end
