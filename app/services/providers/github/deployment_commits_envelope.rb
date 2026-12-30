# frozen_string_literal: true

module Providers
  module Github
    class DeploymentCommitsEnvelope
      def initialize(deployment, client:, seen:)
        @deployment = deployment
        @client = client
        @seen = seen
      end

      def call
        return if is_rollback? || previous_commit_sha == commit_sha
        return unless repository
        return if seen.call(external_id) || linked_before_retention?

        payload = { 'deployment_external_id' => deployment.external_id, 'commits' => shipped_commits }
        { event_type: 'deployment_commits', external_id:, payload:, occurred_at: deployed_at }
      end

      private

      attr_reader :client, :deployment, :seen

      delegate :commit_sha, :created_at, :deployed_at, :is_rollback?, :previous_commit_sha, :previous_created_at,
               to: :deployment, private: true

      def repository
        @repository ||= deployment.repository || ProviderConnection.only_repository
      end

      def external_id
        "compare:#{deployment.external_id}:#{previous_commit_sha || 'root'}"
      end

      def linked_before_retention?
        return false if [created_at, previous_created_at].compact.max > ProviderEvent::RETENTION.ago

        Commit.joins(:deployment).where(sha: commit_sha).exists?(deployments: { deployed_at: ..deployed_at })
      end

      def shipped_commits
        return [deployed_commit] unless previous_commit_sha

        client.for_repository(repository).compare(previous_commit_sha, commit_sha)
      rescue ApiError::NotFound, ApiError::Unprocessable
        [deployed_commit]
      end

      def deployed_commit
        { 'sha' => commit_sha }
      end
    end
  end
end
