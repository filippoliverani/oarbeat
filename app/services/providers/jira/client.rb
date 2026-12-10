# frozen_string_literal: true

module Providers
  module Jira
    class Client
      SEARCH_FIELDS = 'summary,status,issuetype,assignee,resolutiondate,created,updated'
      PER_PAGE = 100
      DEFAULT_RETRY_AFTER = 60

      def initialize(connection, http: Providers.http)
        @connection = connection
        @http = http
      end

      def verify # rubocop:disable Naming/PredicateMethod -- contract name shared by every provider client; raises instead of returning false
        get('/rest/api/3/myself').success?
      end

      def search(jql:, next_page_token: nil)
        params = { jql:, fields: SEARCH_FIELDS, maxResults: PER_PAGE, nextPageToken: next_page_token }.compact
        json = get('/rest/api/3/search/jql', params).json
        [Array(json['issues']), json['nextPageToken']]
      end

      def changelog(issue_key)
        [].tap do |histories|
          loop do
            page = get("/rest/api/3/issue/#{issue_key}/changelog", startAt: histories.size, maxResults: PER_PAGE).json
            values = Array(page['values'])
            histories.concat(values)
            break if page['isLast'] || values.empty?
          end
        end
      end

      private

      attr_reader :connection, :http

      def get(path, params = {})
        response = http.get("#{site_url}#{path}", headers:, params:)
        return response if response.success?

        raise rate_limited(response) || api_error(response)
      end

      def site_url
        url = connection.setting('site_url').to_s.chomp('/')
        return url if url.match?(%r{\Ahttps://}i)

        raise ApiError.new('The Jira site URL must start with https://', status: nil, body: nil)
      end

      def headers
        credentials = Base64.strict_encode64("#{connection.credential('email')}:#{connection.credential('api_token')}")
        { 'Authorization' => "Basic #{credentials}", 'Accept' => 'application/json' }
      end

      def rate_limited(response)
        return unless response.status == 429

        reset_at = Time.current + (response.headers['retry-after'] || DEFAULT_RETRY_AFTER).to_i
        RateLimited.new(error_message(response), status: response.status, body: response.body, reset_at:)
      end

      def api_error(response)
        ApiError.new(error_message(response), status: response.status, body: response.body)
      end

      def error_message(response)
        Array(response.json['errorMessages']).join(', ').presence || response.body
      rescue JSON::ParserError
        response.body
      end
    end
  end
end
