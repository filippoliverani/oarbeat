# frozen_string_literal: true

module Metrics
  class AttributionShare < Base
    ATTRIBUTIONS = PullRequest.attributions.keys.freeze

    Result = Data.define(:counts, :total, :series) do
      def percent(name) = counts[name] * 100.0 / total
    end

    def call(granularity: :week)
      rows = merged_in_range.pluck(:attribution, :merged_at)

      Result.new(counts:, total: rows.size, series: series(rows, granularity))
    end

    def counts
      ATTRIBUTIONS.index_with(0).merge(merged_in_range.group(:attribution).count)
    end

    protected

    def attribution = nil

    private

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
