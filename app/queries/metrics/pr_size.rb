# frozen_string_literal: true

module Metrics
  class PrSize < Base
    Result = Data.define(:count, :median_loc, :median_changed_files, :over_threshold_count, :histogram)

    BINS = { '0–50' => 0..50, '51–200' => 51..200, '201–400' => 201..400, '401–1000' => 401..1000,
             'Over 1000' => 1001.. }.freeze

    def call(threshold: 400)
      result(rows, threshold)
    end

    def by_author(threshold: 400)
      rows.group_by(&:first).transform_values { result(it, threshold) }
    end

    private

    def rows
      @rows ||= scoped_pull_requests.where(merged_at: time_range)
                                    .pluck(:author, :additions, :deletions, :changed_files)
    end

    def result(rows, threshold)
      locs = locs(rows)

      Result.new(count: rows.size, median_loc: percentile(locs, 50),
                 median_changed_files: percentile(rows.map { it.last.to_i }, 50),
                 over_threshold_count: locs.count { it > threshold }, histogram: histogram(locs))
    end

    def locs(rows)
      rows.map { |_, additions, deletions, _| additions.to_i + deletions.to_i }
    end

    def histogram(locs)
      BINS.transform_values { |bin| locs.count { bin.cover?(it) } }
    end
  end
end
