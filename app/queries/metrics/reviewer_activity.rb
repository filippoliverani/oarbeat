# frozen_string_literal: true

module Metrics
  class ReviewerActivity < Base
    Result = Data.define(:reviews_given, :pull_requests_reviewed, :median_first_response_hours,
                         :first_response_count, :changes_requested_count, :changes_requested_share)

    def initialize(reviewer: nil, **)
      super(**)
      @reviewer = reviewer
    end

    def call
      reviews_given = reviews.count
      changes_requested_count = reviews.where(state: 'changes_requested').count
      first_responses = first_response_hours

      Result.new(reviews_given:, pull_requests_reviewed: reviews.distinct.count(:pull_request_id),
                 median_first_response_hours: percentile(first_responses, 50),
                 first_response_count: first_responses.size, changes_requested_count:,
                 changes_requested_share: changes_requested_share(changes_requested_count, reviews_given))
    end

    private

    attr_reader :reviewer

    def reviews
      @reviews ||= by_reviewer(scoped_reviews)
    end

    def first_response_hours
      first_reviews.pluck('pull_requests.opened_at', Arel.sql('MIN(pr_reviews.submitted_at)'))
                   .map { |opened_at, first_reviewed_at| (first_reviewed_at - opened_at) / 1.hour }
    end

    def first_reviews
      by_reviewer(PrReview.given.merge(scoped_pull_requests))
        .group('pr_reviews.pull_request_id', 'pr_reviews.reviewer', 'pull_requests.opened_at')
        .having('MIN(pr_reviews.submitted_at) BETWEEN ? AND ?', time_range.begin, time_range.end)
    end

    def by_reviewer(scope)
      reviewer ? scope.where(reviewer:) : scope
    end

    def changes_requested_share(changes_requested_count, reviews_given)
      return if reviews_given.zero?

      changes_requested_count * 100.0 / reviews_given
    end
  end
end
