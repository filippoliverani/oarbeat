# frozen_string_literal: true

module Metrics
  class UnlinkedPullRequests < Base
    Result = Data.define(:count, :unlinked_count, :percent, :series, :by_attribution)
    Row = Data.define(:attribution, :merged_at, :jira_issue_key)

    def call(granularity: :week)
      rows = scoped_pull_requests.merged.where(merged_at: time_range)
                                 .pluck(:attribution, :merged_at, :jira_issue_key).map { Row.new(*it) }
      unlinked_count = unlinked(rows).size

      Result.new(count: rows.size, unlinked_count:, percent: percent(unlinked_count, rows.size),
                 series: series(rows, granularity), by_attribution: by_attribution(rows))
    end

    private

    def unlinked(rows)
      rows.select { it.jira_issue_key.nil? }
    end

    def series(rows, granularity)
      rows_by_bucket = rows.group_by { bucket(it.merged_at, granularity) }
      buckets(granularity).index_with do |bucket_date|
        bucket_rows = rows_by_bucket.fetch(bucket_date, [])
        percent(unlinked(bucket_rows).size, bucket_rows.size)
      end
    end

    def by_attribution(rows)
      rows_by_attribution = rows.group_by(&:attribution)
      PullRequest.attributions.keys.index_with do |attribution|
        attribution_rows = rows_by_attribution.fetch(attribution, [])
        [unlinked(attribution_rows).size, attribution_rows.size]
      end
    end

    def percent(unlinked_count, count)
      unlinked_count * 100.0 / count if count.positive?
    end
  end
end
