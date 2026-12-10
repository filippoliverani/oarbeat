# frozen_string_literal: true

module Metrics
  class CodeChurn < Base
    WINDOW = 14.days
    EVIDENCE_LIMIT = 20

    LATER_DELETIONS = <<~SQL.squish
      LEFT JOIN LATERAL (
        SELECT SUM(later_files.deletions) AS deletions
        FROM pull_request_files later_files
        INNER JOIN pull_requests later_pull_requests ON later_pull_requests.id = later_files.pull_request_id
        WHERE later_files.path = pull_request_files.path
          AND later_files.pull_request_id <> pull_request_files.pull_request_id
          AND later_pull_requests.merged_at > pull_requests.merged_at
          AND later_pull_requests.merged_at <= pull_requests.merged_at + INTERVAL '14 days'
      ) later ON TRUE
    SQL
    COLUMNS = [
      'pull_requests.id', 'pull_requests.number', 'pull_requests.title', 'pull_requests.merged_at',
      Arel.sql('SUM(pull_request_files.additions)'),
      Arel.sql('SUM(LEAST(pull_request_files.additions, COALESCE(later.deletions, 0)))')
    ].freeze

    Result = Data.define(:churn_percent, :added, :churned, :count, :series, :pull_requests)
    PullRequestChurn = Data.define(:id, :number, :title, :merged_at, :added, :churned) do
      def initialize(added:, churned:, **) = super(added: added.to_i, churned: churned.to_i, **)
    end

    def call(granularity: :week)
      rows = churn_rows
      added = rows.sum(&:added)
      churned = rows.sum(&:churned)

      Result.new(churn_percent: percent(churned, added), added:, churned:, count: in_scope.count,
                 series: series(rows, granularity),
                 pull_requests: rows.select { it.churned.positive? }.max_by(EVIDENCE_LIMIT, &:churned))
    end

    private

    def in_scope
      scoped_pull_requests.merged.where(merged_at: time_range).past_churn_window
    end

    def churn_rows
      PullRequestFile.joins(:pull_request).merge(in_scope).joins(LATER_DELETIONS).group('pull_requests.id')
                     .pluck(*COLUMNS).map { PullRequestChurn.new(*it) }
    end

    def series(rows, granularity)
      rows_by_bucket = rows.group_by { bucket(it.merged_at, granularity) }
      buckets(granularity).index_with do |bucket_date|
        bucket_rows = rows_by_bucket.fetch(bucket_date, [])
        percent(bucket_rows.sum(&:churned), bucket_rows.sum(&:added))
      end
    end

    def percent(churned, added)
      churned * 100.0 / added if added.positive?
    end
  end
end
