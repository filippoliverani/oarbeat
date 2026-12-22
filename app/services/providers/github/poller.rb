# frozen_string_literal: true

module Providers
  module Github
    class Poller < BasePoller # rubocop:disable Metrics/ClassLength -- the phases of one poll in the order they run; pull request and deployment envelopes have their own classes
      FIRST_PAGE = { 'phase' => 'pulls', 'page' => 1 }.freeze
      COMPARE_PHASE = { 'phase' => 'compare' }.freeze
      CHECK_RUN_FIELDS = %w[id name status conclusion started_at completed_at].freeze
      STATUS_FIELDS = %w[id context state updated_at].freeze

      def each_page(since:, cursor: nil)
        cursor ||= FIRST_PAGE
        until cursor == COMPARE_PHASE
          envelopes, cursor = page_at(cursor, since)
          yield envelopes, cursor
        end
        yield compare_envelopes, nil
        yield check_envelopes, nil
      end

      def compare_envelopes(deployments = Deployment.with_previous_commit)
        deployments.filter_map { compare_envelope(it) }
      end

      private

      def repositories = ProviderConnection.tracked_repositories

      def page_at(cursor, since)
        cursor['phase'] == 'deployments' ? deployments_page(cursor, since) : pulls_page(cursor, since)
      end

      def pulls_page(cursor, since)
        repository = cursor_repository(cursor)
        pulls = client.for_repository(repository).pull_requests(page: cursor['page'])
        [pull_request_envelopes(repository, pulls, since), next_cursor(pulls, since, repository, cursor['page'])]
      end

      def deployments_page(cursor, since)
        repository = cursor_repository(cursor)
        environment, page = cursor.values_at('environment', 'page')
        envelopes, more = DeploymentEnvelopes.new(client: client.for_repository(repository), seen: method(:seen?))
                                             .page(environment:, page:, since:)
        following = more ? cursor.merge('page' => page + 1) : next_environment_cursor(repository, after: environment)
        [in_repository(envelopes, repository), following]
      end

      def cursor_repository(cursor)
        ProviderConnection.repository_named(cursor['repository']) || repositories.first
      end

      def next_cursor(pulls, since, repository, page)
        return next_environment_cursor(repository) if pulls.empty? || updated_at(pulls.last) < since

        { 'phase' => 'pulls', 'repository' => repository, 'page' => page + 1 }
      end

      def next_environment_cursor(repository, after: nil)
        environments = connection.setting_list('deploy_environments')
        environment = after ? environments.drop_while { it != after }.second : environments.first
        return next_repository_cursor(repository) unless environment

        { 'phase' => 'deployments', 'repository' => repository, 'environment' => environment, 'page' => 1 }
      end

      def next_repository_cursor(repository)
        following = repositories.drop_while { it != repository }.second
        following ? FIRST_PAGE.merge('repository' => following) : COMPARE_PHASE
      end

      def pull_request_envelopes(repository, pulls, since)
        envelopes = PullRequestEnvelopes.new(client: client.for_repository(repository), seen: method(:seen?))
        in_repository(envelopes.call(pulls, since), repository)
      end

      def in_repository(envelopes, repository)
        envelopes.each { it[:payload]['repository'] = { 'full_name' => repository } }
      end

      def client_for(repository)
        name = repository || (repositories.first if repositories.one?)
        client.for_repository(name) if name
      end

      def compare_envelope(current)
        previous_sha = current.previous_commit_sha
        return if current.is_rollback? || previous_sha == current.commit_sha
        return unless (repository_client = client_for(current.repository))

        external_id = "compare:#{current.external_id}:#{previous_sha || 'root'}"
        return if seen?(external_id) || linked_before_retention?(current)

        payload = { 'deployment_external_id' => current.external_id,
                    'commits' => shipped_commits(current, repository_client) }
        envelope('deployment_commits', external_id, payload, current.deployed_at)
      end

      def linked_before_retention?(current)
        return false if [current.created_at, current.previous_created_at].compact.max > ProviderEvent::RETENTION.ago

        Commit.joins(:deployment).where(sha: current.commit_sha)
              .exists?(deployments: { deployed_at: ..current.deployed_at })
      end

      def shipped_commits(current, repository_client)
        return [{ 'sha' => current.commit_sha }] unless current.previous_commit_sha

        repository_client.compare(current.previous_commit_sha, current.commit_sha)
      rescue ApiError => e
        raise unless [404, 422].include?(e.status)

        [{ 'sha' => current.commit_sha }]
      end

      def check_envelopes
        PullRequest.where(state: 'open').where.not(head_sha: nil).distinct.pluck(:repository, :head_sha)
                   .filter_map { |repository, sha| check_envelope(client_for(repository), sha) }
      end

      def check_envelope(repository_client, sha)
        return unless repository_client

        payload = checks_payload(repository_client, sha)
        return if payload['check_runs'].empty? && payload['statuses'].empty?

        external_id = "poll:commit_checks:#{sha}:#{Digest::SHA256.hexdigest(payload.to_json).first(16)}"
        envelope('commit_checks', external_id, payload, Time.current) unless seen?(external_id)
      end

      def checks_payload(repository_client, sha)
        { 'sha' => sha,
          'check_runs' => results_or_none { repository_client.check_runs(sha) }.map { it.slice(*CHECK_RUN_FIELDS) },
          'statuses' => results_or_none { repository_client.commit_statuses(sha) }.map { it.slice(*STATUS_FIELDS) } }
      end

      def results_or_none
        yield
      rescue ApiError => e
        raise if e.is_a?(RateLimited) || [403, 404, 422].exclude?(e.status)

        []
      end

      def envelope(event_type, external_id, payload, occurred_at)
        { event_type:, external_id:, payload:, occurred_at: }
      end

      def updated_at(pull)
        Time.iso8601(pull['updated_at'])
      end
    end
  end
end
