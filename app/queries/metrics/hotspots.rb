# frozen_string_literal: true

module Metrics
  class Hotspots < Base
    SHIPPED_JOINS = <<~SQL.squish
      LEFT JOIN commits merge_commits ON merge_commits.sha = pull_requests.merge_commit_sha
      LEFT JOIN deployments shipped ON shipped.id = merge_commits.deployment_id
        AND #{PullRequest::SHIPPED_TO_PRODUCTION}
    SQL
    LINES_CHANGED = 'SUM(pull_request_files.additions + pull_request_files.deletions)'
    PULL_REQUEST_COUNT = 'COUNT(DISTINCT pull_request_files.pull_request_id)'
    DEPLOY_COUNT = 'COUNT(DISTINCT shipped.id)'
    FILE = ['pull_requests.repository', 'pull_request_files.path'].freeze
    COLUMNS = [*FILE, Arel.sql(LINES_CHANGED), Arel.sql(PULL_REQUEST_COUNT), Arel.sql(DEPLOY_COUNT)].freeze
    FAILED_DEPLOY_COUNT = 'COUNT(DISTINCT shipped.id) FILTER (WHERE shipped.id IN (?))'
    ANALYSIS_JOIN = 'LEFT JOIN analyzed_files ON analyzed_files.path = pull_request_files.path ' \
                    'AND analyzed_files.repository = pull_requests.repository'
    COMPLEXITY = 'MAX(analyzed_files.complexity)'
    SMELLS = 'MAX(analyzed_files.smells)'
    RANK = "(#{LINES_CHANGED}) * #{COMPLEXITY}".freeze
    ANALYSIS_COLUMNS = [
      Arel.sql(COMPLEXITY), Arel.sql(SMELLS), Arel.sql('MAX(analyzed_files.debt_minutes)'), Arel.sql(RANK)
    ].freeze
    RANK_ORDER = "#{RANK} DESC NULLS LAST, #{LINES_CHANGED} DESC, pull_request_files.path, " \
                 'pull_requests.repository'.freeze
    POSITION = "ROW_NUMBER() OVER (ORDER BY #{RANK_ORDER})".freeze
    PEAK_RANK = "MAX(#{RANK}) OVER ()".freeze
    PEAK_LINES_CHANGED = "MAX(#{LINES_CHANGED}) OVER ()".freeze
    TOP = 20

    Result = Data.define(:rows, :peak_rank, :peak_lines_changed, :count, :file_count, :merged_count,
                         :stored_file_count, :analyzed_at)
    Row = Data.define(:repository, :path, :lines_changed, :pull_request_count, :deploy_count,
                      :failed_deploy_count, :complexity, :smells, :debt_minutes, :rank, :position) do
      def analyzed? = !smells.nil?

      def rating = CodeRating.for(debt_minutes)
    end

    def call(limit: TOP, offset: 0, sort: nil)
      rows, peak_rank, peak_lines_changed = page(limit, offset, sort)
      Result.new(rows:, peak_rank:, peak_lines_changed:,
                 count: files.distinct.count(:pull_request_id), file_count:, merged_count: merged_pull_requests.count,
                 stored_file_count: count_files(merged_files), analyzed_at:)
    end

    def sort_columns
      columns = [
        ListSort::Column.new('lines_changed', 'Lines changed', LINES_CHANGED, :count),
        ListSort::Column.new('pull_requests', 'PRs', PULL_REQUEST_COUNT, :count),
        ListSort::Column.new('deploys', 'Deploys', DEPLOY_COUNT, :count),
        ListSort::Column.new('failed_deploys', 'Failed deploys', failed_deploy_count, :count)
      ]
      analyzed_at ? [rank_column, *columns.insert(2, *analysis_sort_columns)] : columns
    end

    def top_files(limit: TOP)
      ordered_files(nil).limit(limit).pluck(*FILE)
    end

    def file_count
      count_files(files)
    end

    private

    def count_files(scope)
      PullRequestFile.from(scope.distinct.select(*FILE), :pull_request_files).count
    end

    def page(limit, offset, sort)
      plucked = ordered_files(sort).limit(limit).offset(offset)
                                   .pluck(*COLUMNS, failed_deploy_count, *ANALYSIS_COLUMNS,
                                          *[POSITION, PEAK_RANK, PEAK_LINES_CHANGED].map { Arel.sql(it) })
      peaks = plucked.first&.last(2) || [nil, nil]
      [plucked.map { Row.new(*it.first(Row.members.size)) }, *peaks]
    end

    def ordered_files(sort)
      rank_order = Arel.sql(RANK_ORDER)
      sort ? sort.apply(grouped_files, tiebreaker: rank_order) : grouped_files.order(rank_order)
    end

    def grouped_files
      files.joins(SHIPPED_JOINS).joins(ANALYSIS_JOIN).group(*FILE)
    end

    def rank_column = ListSort::Column.new('rank', 'Rank', RANK, :score)

    def analysis_sort_columns
      [ListSort::Column.new('complexity', 'Complexity', COMPLEXITY, :score),
       ListSort::Column.new('smells', 'Smells', SMELLS, :count)]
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

    def failed_deploy_count
      @failed_deploy_count ||= begin
        failed_ids = Deployment.failed_ids(time_range.begin..Time.current).presence || [nil]
        Arel.sql(PullRequestFile.sanitize_sql_array([FAILED_DEPLOY_COUNT, failed_ids]))
      end
    end
  end
end
