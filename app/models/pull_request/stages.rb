# frozen_string_literal: true

class PullRequest
  module Stages
    extend ActiveSupport::Concern

    CODING_SQL = lambda { |issue_started|
      "pull_requests.opened_at - LEAST(#{issue_started}, pull_requests.first_commit_at)"
    }
    STAGE_HOURS_SQL = lambda { |interval|
      "CASE WHEN #{interval} IS NOT NULL THEN GREATEST(EXTRACT(EPOCH FROM #{interval}) / 3600.0, 0)::float END"
    }
    STAGE_SQL = {
      'coding' => CODING_SQL['issues.started_at'],
      'pickup' => 'pull_requests.first_reviewed_at - pull_requests.opened_at',
      'review' => 'pull_requests.merged_at - pull_requests.first_reviewed_at',
      'deploy' => 'shipped.deployed_at - pull_requests.merged_at'
    }.transform_values(&STAGE_HOURS_SQL).freeze
    STAGE_COLUMNS = STAGE_SQL.keys.index_with { "#{it}_hours" }.freeze

    class_methods do
      def with_stages(for_author: nil)
        return with_own_stages.where(author: for_author) if for_author

        unscoped.from(merged_with_stage_ends.select('pull_requests.*', *stage_columns(STAGE_SQL)), :pull_requests)
      end

      def with_own_stages
        unscoped.from(own_stages(merged_with_stage_ends), :pull_requests)
      end

      private

      def merged_with_stage_ends
        merged.joins(<<~SQL.squish)
          LEFT JOIN issues ON issues.external_id = pull_requests.jira_issue_key
          LEFT JOIN commits merge_commits ON merge_commits.sha = pull_requests.merge_commit_sha
          LEFT JOIN deployments shipped ON shipped.id = merge_commits.deployment_id AND #{SHIPPED_TO_PRODUCTION}
        SQL
      end

      def own_stages(inner)
        own_issue_started = 'CASE WHEN jira_identities.github_login = pull_requests.author THEN issues.started_at END'
        own_coding = STAGE_HOURS_SQL[CODING_SQL[own_issue_started]]
        inner.joins('LEFT JOIN jira_identities ON jira_identities.account_id = issues.assignee_account_id')
             .select('pull_requests.*', *stage_columns(STAGE_SQL.merge('coding' => own_coding)))
      end

      def stage_columns(stage_sql)
        stage_sql.map { |stage, sql| "#{sql} AS #{stage}_hours" }
      end
    end
  end
end
