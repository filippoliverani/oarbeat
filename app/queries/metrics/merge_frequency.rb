# frozen_string_literal: true

module Metrics
  class MergeFrequency < Base
    Result = Data.define(:per_contributor_per_week, :merged_count, :contributor_count)

    def call
      merged_by_author = scoped_pull_requests.by_contributors.merged.where(merged_at: time_range).group(:author).count
      merged_count = merged_by_author.values.sum
      contributor_count = merged_by_author.size

      Result.new(per_contributor_per_week: per_week(merged_count, contributor_count), merged_count:, contributor_count:)
    end

    private

    def per_week(merged_count, contributor_count)
      merged_count.fdiv(contributor_count) / (days / 7.0) if contributor_count.positive?
    end
  end
end
