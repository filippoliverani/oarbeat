# frozen_string_literal: true

module Metrics
  class Hotspots < Base
    class RankedFiles
      JOINS = <<~SQL.squish
        LEFT JOIN commits merge_commits ON merge_commits.sha = pull_requests.merge_commit_sha
        LEFT JOIN deployments shipped ON shipped.id = merge_commits.deployment_id
          AND #{PullRequest::SHIPPED_TO_PRODUCTION}
        LEFT JOIN analyzed_files ON analyzed_files.path = pull_request_files.path
          AND analyzed_files.repository = pull_requests.repository
      SQL
      MEASURES = {
        lines_changed: 'SUM(pull_request_files.additions + pull_request_files.deletions)',
        pull_request_count: 'COUNT(DISTINCT pull_request_files.pull_request_id)',
        deploy_count: 'COUNT(DISTINCT shipped.id)',
        failed_deploy_count: 'COUNT(DISTINCT shipped.id) FILTER (WHERE shipped.id IN (:failed_deploy_ids))',
        complexity: 'MAX(analyzed_files.complexity)',
        smells: 'MAX(analyzed_files.smells)',
        debt_minutes: 'MAX(analyzed_files.debt_minutes)'
      }.freeze
      RANK = "(#{MEASURES[:lines_changed]}) * #{MEASURES[:complexity]}".freeze
      RANK_ORDER = "#{RANK} DESC NULLS LAST, #{MEASURES[:lines_changed]} DESC, pull_request_files.path, " \
                   'pull_requests.repository'.freeze
      POSITION_AND_PEAKS = [
        "ROW_NUMBER() OVER (ORDER BY #{RANK_ORDER})", "MAX(#{RANK}) OVER ()",
        "MAX(#{MEASURES[:lines_changed]}) OVER ()"
      ].freeze

      def initialize(files, failed_since:)
        @files = files
        @failed_since = failed_since
      end

      def page(limit, offset, sort)
        plucked = ordered_files(sort).limit(limit).offset(offset)
                                     .pluck(*FILE, *[*measures.values, RANK, *POSITION_AND_PEAKS].map { Arel.sql(it) })
        peaks = plucked.first&.last(2) || [nil, nil]
        [plucked.map { Row.new(*it.first(Row.members.size)) }, *peaks]
      end

      def top(limit)
        ordered_files(nil).limit(limit).pluck(*FILE)
      end

      def measures
        @measures ||= MEASURES.merge(
          failed_deploy_count: PullRequestFile.sanitize_sql_array(
            [MEASURES[:failed_deploy_count], { failed_deploy_ids: }]
          )
        )
      end

      private

      attr_reader :failed_since, :files

      def ordered_files(sort)
        rank_order = Arel.sql(RANK_ORDER)
        sort ? sort.apply(grouped_files, tiebreaker: rank_order) : grouped_files.order(rank_order)
      end

      def grouped_files
        files.joins(JOINS).group(*FILE)
      end

      def failed_deploy_ids
        @failed_deploy_ids ||= Deployment.failed_ids(failed_since..Time.current).presence || [nil]
      end
    end
  end
end
