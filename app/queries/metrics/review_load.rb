# frozen_string_literal: true

module Metrics
  class ReviewLoad < Base
    Result = Data.define(:median_hours_to_first_review, :average_review_cycles, :count, :reviewed_count,
                         :awaiting_review_count, :reviews_by_reviewer, :review_count)

    def call
      named = with_logins
      named.with(reviews_by_reviewer: numbered(named.reviews_by_reviewer))
    end

    def with_logins
      rows = scoped_pull_requests.where(opened_at: time_range).pluck(:opened_at, :first_reviewed_at, :review_cycles)
      reviewed = rows.select { |_, first_reviewed_at, _| first_reviewed_at }
      by_reviewer = reviews_by_reviewer

      Result.new(median_hours_to_first_review: percentile(hours_to_first_review(reviewed), 50),
                 average_review_cycles: average_review_cycles(reviewed), count: rows.size,
                 reviewed_count: reviewed.size, awaiting_review_count: scoped_pull_requests.awaiting_review.count,
                 reviews_by_reviewer: by_reviewer, review_count: by_reviewer.sum(&:last))
    end

    private

    def hours_to_first_review(reviewed)
      reviewed.map { |opened_at, first_reviewed_at, _| (first_reviewed_at - opened_at) / 1.hour }
    end

    def average_review_cycles(reviewed)
      return if reviewed.empty?

      reviewed.sum(&:last).fdiv(reviewed.size)
    end

    def reviews_by_reviewer
      scoped_reviews.group(:reviewer).count.sort_by { |login, count| [-count, login] }
    end

    def numbered(reviews_by_reviewer)
      reviews_by_reviewer.each_with_index.map { |(_, count), index| ["Reviewer #{index + 1}", count] }
    end
  end
end
