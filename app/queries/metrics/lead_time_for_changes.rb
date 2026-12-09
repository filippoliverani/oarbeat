# frozen_string_literal: true

module Metrics
  class LeadTimeForChanges < Base
    Result = Data.define(:p50_hours, :p90_hours, :count, :undeployed_count, :series)

    def call(granularity: :week)
      rows = shipped_rows
      hours = rows.map(&:first)

      Result.new(p50_hours: percentile(hours, 50), p90_hours: percentile(hours, 90), count: rows.size,
                 undeployed_count: scoped_pull_requests.undeployed.where(merged_at: time_range).count,
                 series: series(rows, granularity))
    end

    private

    def shipped_rows
      shipped = scoped_pull_requests.merged.deployed
                                    .where('shipped.deployed_at BETWEEN ? AND ?', time_range.begin, time_range.end)
      PullRequest.unscoped.from(shipped, :pull_requests).pluck(:lead_time_hours, :deployed_at)
    end

    def series(rows, granularity)
      hours_by_bucket = rows.group_by { |_, deployed_at| bucket(deployed_at, granularity) }
                            .transform_values { |bucket_rows| bucket_rows.map(&:first) }
      buckets(granularity).index_with do |bucket_date|
        hours = hours_by_bucket.fetch(bucket_date, [])
        { p50: percentile(hours, 50), p90: percentile(hours, 90) }
      end
    end
  end
end
