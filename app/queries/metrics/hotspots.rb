# frozen_string_literal: true

module Metrics
  class Hotspots < Base
    FILE = ['pull_requests.repository', 'pull_request_files.path'].freeze
    TOP = 20

    Result = Data.define(:rows, :peak_rank, :peak_lines_changed, :count, :file_count, :merged_count,
                         :stored_file_count, :analyzed_at)
    Row = Data.define(:repository, :path, :lines_changed, :pull_request_count, :deploy_count,
                      :failed_deploy_count, :complexity, :smells, :debt_minutes, :rank, :position) do
      def analyzed? = !smells.nil?

      def rating = CodeRating.for(debt_minutes)
    end

    def call(limit: TOP, offset: 0, sort: nil)
      rows, peak_rank, peak_lines_changed = ranked_files.page(limit, offset, sort)
      Result.new(rows:, peak_rank:, peak_lines_changed:,
                 count: files.distinct.count(:pull_request_id), file_count:, merged_count: merged_pull_requests.count,
                 stored_file_count: count_files(merged_files), analyzed_at:)
    end

    def sort_columns
      columns = [
        ListSort::Column.new('lines_changed', 'Lines changed', measures[:lines_changed], :count),
        ListSort::Column.new('pull_requests', 'PRs', measures[:pull_request_count], :count),
        ListSort::Column.new('deploys', 'Deploys', measures[:deploy_count], :count),
        ListSort::Column.new('failed_deploys', 'Failed deploys', measures[:failed_deploy_count], :count)
      ]
      analyzed_at ? [rank_column, *columns.insert(2, *analysis_sort_columns)] : columns
    end

    def top_files(limit: TOP)
      ranked_files.top(limit)
    end

    def file_count
      count_files(files)
    end

    private

    delegate :measures, to: :ranked_files, private: true

    def ranked_files
      @ranked_files ||= RankedFiles.new(files, failed_since: time_range.begin)
    end

    def count_files(scope)
      PullRequestFile.from(scope.distinct.select(*FILE), :pull_request_files).count
    end

    def rank_column = ListSort::Column.new('rank', 'Rank', RankedFiles::RANK, :score)

    def analysis_sort_columns
      [ListSort::Column.new('complexity', 'Complexity', measures[:complexity], :score),
       ListSort::Column.new('smells', 'Smells', measures[:smells], :count)]
    end

    def analyzed_at
      return @analyzed_at if defined?(@analyzed_at)

      @analyzed_at = CodeAnalysisRun.tracked.in_repository(repository).latest_analyzed_at
    end

    def files
      merged_files.excluding_non_code
    end

    def merged_files
      PullRequestFile.joins(:pull_request).merge(merged_pull_requests)
    end

    def merged_pull_requests
      scoped_pull_requests.merged.where(merged_at: time_range)
    end
  end
end
