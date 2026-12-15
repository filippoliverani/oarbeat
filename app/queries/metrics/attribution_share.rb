# frozen_string_literal: true

module Metrics
  class AttributionShare < Base
    ATTRIBUTIONS = PullRequest.attributions.keys.freeze

    Result = Data.define(:counts, :total, :series) do
      def percent(name) = counts[name] * 100.0 / total
    end

    def call(granularity: :week)
      result(merged_in_range.pluck(:attribution, :merged_at), granularity)
    end

    def by_author(granularity: :week)
      merged_in_range.pluck(:author, :attribution, :merged_at).group_by(&:first)
                     .transform_values { |rows| result(rows.map { it.drop(1) }, granularity) }
    end

    def counts
      with_zeros(merged_in_range.group(:attribution).count)
    end

    protected

    def attribution = nil

    private

    def result(rows, granularity)
      Result.new(counts: with_zeros(rows.map(&:first).tally), total: rows.size, series: series(rows, granularity))
    end

    def with_zeros(counts)
      ATTRIBUTIONS.index_with(0).merge(counts)
    end

    def merged_in_range
      scoped_pull_requests.merged.where(merged_at: time_range)
    end

    def series(rows, granularity)
      counts_by_bucket = rows.group_by(&:first).transform_values do |attributed|
        attributed.map { bucket(it.last, granularity) }.tally
      end
      ATTRIBUTIONS.index_with do |name|
        buckets(granularity).index_with { counts_by_bucket.fetch(name, {}).fetch(it, 0) }
      end
    end
  end
end
