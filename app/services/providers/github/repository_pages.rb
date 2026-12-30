# frozen_string_literal: true

module Providers
  module Github
    class RepositoryPages
      FIRST_PAGE = { 'phase' => 'pulls', 'page' => 1 }.freeze
      COMPARE_PHASE = { 'phase' => 'compare' }.freeze

      def initialize(client:, connection:, seen:, since:)
        @client = client
        @connection = connection
        @seen = seen
        @since = since
      end

      def each(cursor)
        cursor ||= FIRST_PAGE
        until cursor == COMPARE_PHASE
          envelopes, cursor = page_at(cursor)
          yield envelopes, cursor
        end
      end

      private

      attr_reader :client, :connection, :seen, :since

      def repositories = ProviderConnection.tracked_repositories

      def page_at(cursor)
        cursor['phase'] == 'deployments' ? deployments_page(cursor) : pulls_page(cursor)
      end

      def pulls_page(cursor)
        repository = cursor_repository(cursor)
        pulls = client.for_repository(repository).pull_requests(page: cursor['page'])
        [pull_request_envelopes(repository, pulls), next_cursor(pulls, repository, cursor['page'])]
      end

      def deployments_page(cursor)
        repository = cursor_repository(cursor)
        environment, page = cursor.values_at('environment', 'page')
        envelopes, more = DeploymentEnvelopes.new(client: client.for_repository(repository), seen:)
                                             .page(environment:, page:, since:)
        following = more ? cursor.merge('page' => page + 1) : next_environment_cursor(repository, after: environment)
        [in_repository(envelopes, repository), following]
      end

      def cursor_repository(cursor)
        ProviderConnection.repository_named(cursor['repository']) || repositories.first
      end

      def next_cursor(pulls, repository, page)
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

      def pull_request_envelopes(repository, pulls)
        repository_client = client.for_repository(repository)
        envelopes = pulls.select { updated_at(it) >= since }
                         .flat_map { PullRequestEnvelopes.new(it, client: repository_client, seen:).call }
        in_repository(envelopes, repository)
      end

      def in_repository(envelopes, repository)
        envelopes.each { it[:payload]['repository'] = { 'full_name' => repository } }
      end

      def updated_at(pull)
        Time.iso8601(pull['updated_at'])
      end
    end
  end
end
