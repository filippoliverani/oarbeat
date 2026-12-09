# frozen_string_literal: true

module Metrics
  class ContributorMedians < Base
    Result = Data.define(:pull_requests_merged, :authors, :reviews_given, :reviewers)

    def call
      merged = merged_by_author.values
      reviews = scoped_reviews.group(:reviewer).count.values

      Result.new(pull_requests_merged: percentile(merged, 50), authors: merged.size,
                 reviews_given: percentile(reviews, 50), reviewers: reviews.size)
    end

    private

    def merged_by_author
      scoped_pull_requests.merged.where(merged_at: time_range).group(:author).count
                          .reject { |login, _| Contributor.excluded?(login) }
    end
  end
end
