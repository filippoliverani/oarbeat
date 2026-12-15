# frozen_string_literal: true

module Metrics
  class CycleTimeBreakdown < Base
    STAGES = PullRequest::STAGE_SQL.keys.freeze
    HOURS_COLUMNS = STAGES.map { :"#{it}_hours" }.freeze

    Result = Data.define(:coding_hours, :pickup_hours, :review_hours, :deploy_hours, :count, :stage_counts,
                         :slowest_stage, :series)

    def call(granularity: :week)
      result(stage_rows, granularity)
    end

    def by_author(granularity: :week)
      scoped_pull_requests.with_own_stages.where(merged_at: time_range)
                          .pluck(:author, *HOURS_COLUMNS, :merged_at)
                          .group_by(&:first).transform_values { |rows| result(rows.map { it.drop(1) }, granularity) }
    end

    private

    def result(rows, granularity)
      hours = STAGES.each_with_index.to_h { |stage, index| [stage, rows.filter_map { it[index] }] }
      medians = hours.transform_values { percentile(it, 50) }

      Result.new(**medians.transform_keys { :"#{it}_hours" },
                 count: rows.size, stage_counts: hours.transform_values(&:size),
                 slowest_stage: medians.compact.max_by(&:last)&.first, series: series(rows, granularity))
    end

    def stage_rows
      scoped_pull_requests.with_stages(for_author: author).where(merged_at: time_range)
                          .pluck(*HOURS_COLUMNS, :merged_at)
    end

    def series(rows, granularity)
      rows_by_bucket = rows.group_by { bucket(it.last, granularity) }
      STAGES.each_with_index.to_h do |stage, index|
        [stage, buckets(granularity).index_with do |bucket_date|
          percentile(rows_by_bucket.fetch(bucket_date, []).filter_map { it[index] }, 50)
        end]
      end
    end
  end
end
