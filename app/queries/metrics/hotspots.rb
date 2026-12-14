# frozen_string_literal: true

module Metrics
  class Hotspots < Base
    SHIPPED_JOINS = <<~SQL.squish
      LEFT JOIN commits merge_commits ON merge_commits.sha = pull_requests.merge_commit_sha
      LEFT JOIN deployments shipped ON shipped.id = merge_commits.deployment_id
        AND #{PullRequest::SHIPPED_TO_PRODUCTION}
    SQL
    LINES_CHANGED = 'SUM(pull_request_files.additions + pull_request_files.deletions)'
    COLUMNS = [
      :path, Arel.sql(LINES_CHANGED), Arel.sql('COUNT(DISTINCT pull_request_files.pull_request_id)'),
      Arel.sql('COUNT(DISTINCT shipped.id)')
    ].freeze
    FAILED_DEPLOY_COUNT = 'COUNT(DISTINCT shipped.id) FILTER (WHERE shipped.id IN (?))'
    ANALYSIS_JOIN = 'LEFT JOIN analyzed_files ON analyzed_files.path = pull_request_files.path ' \
                    'AND analyzed_files.repository = ?'
    RANK = "(#{LINES_CHANGED}) * MAX(analyzed_files.complexity)".freeze
    ANALYSIS_COLUMNS = [
      Arel.sql('MAX(analyzed_files.complexity)'), Arel.sql('MAX(analyzed_files.smells)'),
      Arel.sql('MAX(analyzed_files.debt_minutes)'), Arel.sql(RANK)
    ].freeze

    Result = Data.define(:rows, :top_row, :count, :file_count, :merged_count, :stored_file_count, :analyzed_at)
    Row = Data.define(:path, :lines_changed, :pull_request_count, :deploy_count, :failed_deploy_count,
                      :complexity, :smells, :debt_minutes, :rank) do
      def analyzed? = !smells.nil?

      def rating = CodeRating.for(debt_minutes)
    end

    def call(limit: 20, offset: 0)
      page = rows(limit, offset)
      Result.new(rows: page, top_row: top_row(page, offset),
                 count: files.distinct.count(:pull_request_id), file_count:, merged_count: merged_pull_requests.count,
                 stored_file_count: merged_files.distinct.count(:path),
                 analyzed_at: CodeAnalysisRun.tracked.latest_analyzed_at)
    end

    def file_count
      files.distinct.count(:path)
    end

    private

    def rows(limit, offset)
      files.joins(SHIPPED_JOINS).joins(analysis_join).group(:path)
           .order(Arel.sql("#{RANK} DESC NULLS LAST, #{LINES_CHANGED} DESC"), :path).limit(limit).offset(offset)
           .pluck(*COLUMNS, failed_deploy_count, *ANALYSIS_COLUMNS).map { Row.new(*it) }
    end

    def top_row(page, offset)
      offset.zero? ? page.first : rows(1, 0).first
    end

    def analysis_join
      PullRequestFile.sanitize_sql_array([ANALYSIS_JOIN, ProviderConnection.tracked_repository])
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
      failed_ids = Deployment.failed_ids(time_range.begin..Time.current).presence || [nil]
      Arel.sql(PullRequestFile.sanitize_sql_array([FAILED_DEPLOY_COUNT, failed_ids]))
    end
  end
end
