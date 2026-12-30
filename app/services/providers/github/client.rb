# frozen_string_literal: true

module Providers
  module Github
    class Client
      API_URL = 'https://api.github.com'
      PER_PAGE = 100

      def initialize(connection, repository: connection.setting_list('repo').first, http: Providers.http)
        @connection = connection
        @repository = repository
        @http = http
      end

      def for_repository(name)
        self.class.new(connection, repository: name, http:)
      end

      def verify
        connection.setting_list('repo', [nil]).each { for_repository(it).verify_repository }
      end

      def pull_requests(page:)
        get("#{repo_path}/pulls", state: 'all', sort: 'updated', direction: 'desc', per_page: PER_PAGE, page:).json
      end

      def pull_request(number)
        get("#{repo_path}/pulls/#{number}").json
      end

      def pull_request_commits(number)
        all_pages { |page| get("#{repo_path}/pulls/#{number}/commits", per_page: PER_PAGE, page:).json }
      end

      def pull_request_reviews(number)
        all_pages { |page| get("#{repo_path}/pulls/#{number}/reviews", per_page: PER_PAGE, page:).json }
      end

      def pull_request_files(number)
        all_pages { |page| get("#{repo_path}/pulls/#{number}/files", per_page: PER_PAGE, page:).json }
      end

      def compare(base_sha, head_sha)
        all_pages do |page|
          get("#{repo_path}/compare/#{base_sha}...#{head_sha}", per_page: PER_PAGE, page:).json['commits']
        end
      end

      def check_runs(sha)
        all_pages do |page|
          get("#{repo_path}/commits/#{sha}/check-runs", filter: 'latest', per_page: PER_PAGE, page:).json['check_runs']
        end
      end

      def commit_statuses(sha)
        all_pages { |page| get("#{repo_path}/commits/#{sha}/status", per_page: PER_PAGE, page:).json['statuses'] }
      end

      def deployments(environment:, page:)
        get("#{repo_path}/deployments", environment:, per_page: PER_PAGE, page:).json
      end

      def deployment_statuses(id)
        get("#{repo_path}/deployments/#{id}/statuses", per_page: PER_PAGE).json
      end

      protected

      def verify_repository
        get(repo_path)
      rescue ApiError => e
        raise ApiError.new("#{e.message} (#{repository})", status: e.status, body: e.body)
      end

      private

      attr_reader :connection, :http, :repository

      def repo_path
        "/repos/#{repository}"
      end

      def all_pages
        1.step.each_with_object([]) do |page, items|
          batch = yield page
          items.concat(batch)
          break items if batch.size < PER_PAGE
        end
      end

      def get(path, params = {})
        response = http.get("#{API_URL}#{path}", headers:, params:)
        return response if response.success?

        raise ErrorResponse.new(response).error
      end

      def headers
        { 'Authorization' => "Bearer #{connection.credential('api_token')}", 'Accept' => 'application/vnd.github+json' }
      end
    end
  end
end
