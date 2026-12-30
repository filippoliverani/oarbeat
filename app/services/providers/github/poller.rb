# frozen_string_literal: true

module Providers
  module Github
    class Poller < BasePoller
      CHECK_RUN_FIELDS = %w[id name status conclusion started_at completed_at].freeze
      STATUS_FIELDS = %w[id context state updated_at].freeze

      def each_page(since:, cursor: nil, &)
        RepositoryPages.new(client:, connection:, seen: method(:seen?), since:).each(cursor, &)
        yield compare_envelopes, nil
        yield check_envelopes, nil
      end

      def compare_envelopes(deployments = Deployment.with_previous_commit)
        deployments.filter_map { DeploymentCommitsEnvelope.new(it, client:, seen: method(:seen?)).call }
      end

      private

      def check_envelopes
        open_heads = PullRequest.where(state: 'open').where.not(head_sha: nil).distinct.pluck(:repository, :head_sha)
        open_heads.filter_map do |repository, sha|
          check_envelope(repository || ProviderConnection.only_repository, sha)
        end
      end

      def check_envelope(repository, sha)
        return unless repository

        payload = checks_payload(client.for_repository(repository), sha)
        return if payload['check_runs'].empty? && payload['statuses'].empty?

        external_id = "poll:commit_checks:#{sha}:#{Digest::SHA256.hexdigest(payload.to_json).first(16)}"
        { event_type: 'commit_checks', external_id:, payload:, occurred_at: Time.current } unless seen?(external_id)
      end

      def checks_payload(repository_client, sha)
        { 'sha' => sha,
          'check_runs' => results_or_none { repository_client.check_runs(sha) }.map { it.slice(*CHECK_RUN_FIELDS) },
          'statuses' => results_or_none { repository_client.commit_statuses(sha) }.map { it.slice(*STATUS_FIELDS) } }
      end

      def results_or_none
        yield
      rescue ApiError::Forbidden, ApiError::NotFound, ApiError::Unprocessable
        []
      end
    end
  end
end
