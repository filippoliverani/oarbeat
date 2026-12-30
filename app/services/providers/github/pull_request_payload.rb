# frozen_string_literal: true

module Providers
  module Github
    class PullRequestPayload
      COPIED_FIELDS = %w[number title additions deletions changed_files draft].freeze

      def initialize(pull_request, jira_project_key:)
        @pull_request = pull_request
        @jira_project_key = jira_project_key
      end

      def attributes
        {
          external_id: pull_request['id'].to_s, author: pull_request.dig('user', 'login'),
          opened_at: pull_request['created_at'], labels: pull_request['labels']&.pluck('name'),
          head_branch:, jira_issue_key:, **merge_attributes, **pull_request.slice(*COPIED_FIELDS).symbolize_keys
        }
      end

      def head_sha
        pull_request.dig('head', 'sha')
      end

      def updated_at
        pull_request['updated_at']
      end

      def without_issue_key?
        (pull_request.key?('head') || pull_request.key?('title')) && jira_issue_key.nil?
      end

      private

      attr_reader :jira_project_key, :pull_request

      def merge_attributes
        merged_at = pull_request['merged_at']
        return { state: pull_request['state'] } unless merged_at

        { state: 'merged', merged_at:, merge_commit_sha: pull_request['merge_commit_sha'] }
      end

      def head_branch
        pull_request.dig('head', 'ref')
      end

      def jira_issue_key
        PullRequest.extract_jira_issue_key(head_branch, pull_request['title'], project_key: jira_project_key)
      end
    end
  end
end
