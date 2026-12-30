# frozen_string_literal: true

module Metrics
  class ContributorMedians < Base
    Result = Data.define(:pull_requests_merged, :authors, :reviews_given, :reviewers,
                         :merged_by_author, :reviews_by_reviewer, :reviewed_by_reviewer) do
      def logins = (merged_by_author.keys | reviews_by_reviewer.keys).sort_by(&:downcase)
    end

    def call
      merged = merged_by_author
      reviews = reviews_by_reviewer

      Result.new(pull_requests_merged: percentile(merged.values, 50), authors: merged.size,
                 reviews_given: percentile(reviews.values, 50), reviewers: reviews.size,
                 merged_by_author: merged, reviews_by_reviewer: reviews, reviewed_by_reviewer:)
    end

    private

    def merged_by_author
      scoped_pull_requests.merged.where(merged_at: time_range).group(:author).count
                          .reject { |login, _| Contributor.excluded?(login) }
    end

    def reviews_by_reviewer
      reviewer_rows.to_h { |login, count, _| [login, count] }
    end

    def reviewed_by_reviewer
      reviewer_rows.to_h { |login, _, reviewed| [login, reviewed] }
    end

    def reviewer_rows
      @reviewer_rows ||= scoped_reviews.group(:reviewer)
                                       .pluck(:reviewer, Arel.sql('COUNT(*)'),
                                              Arel.sql('COUNT(DISTINCT pr_reviews.pull_request_id)'))
    end
  end
end
