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

    Result = Data.define(:rows, :count, :file_count, :merged_count, :stored_file_count)
    Row = Data.define(:path, :lines_changed, :pull_request_count, :deploy_count, :failed_deploy_count)

    def call(limit: 20)
      Result.new(rows: rows(limit), count: files.distinct.count(:pull_request_id),
                 file_count: files.distinct.count(:path), merged_count: merged_pull_requests.count,
                 stored_file_count: merged_files.distinct.count(:path))
    end

    private

    def rows(limit)
      files.joins(SHIPPED_JOINS).group(:path).order(Arel.sql("#{LINES_CHANGED} DESC"), :path).limit(limit)
           .pluck(*COLUMNS, failed_deploy_count).map { Row.new(*it) }
    end

    def files
      merged_files.excluding_generated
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
