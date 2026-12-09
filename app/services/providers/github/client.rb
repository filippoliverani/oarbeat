# frozen_string_literal: true

module Providers
  module Github
    class Client
      API_URL = 'https://api.github.com'

      def initialize(connection, http: Providers.http)
        @connection = connection
        @http = http
      end

      def verify # rubocop:disable Naming/PredicateMethod -- contract name shared by every provider client; raises instead of returning false
        get(repo_path).success?
      end

      private

      attr_reader :connection, :http

      def repo_path
        "/repos/#{connection.setting('repo')}"
      end

      def get(path, params = {})
        response = http.get("#{API_URL}#{path}", headers:, params:)
        return response if response.success?

        raise rate_limited(response) || api_error(response)
      end

      def headers
        { 'Authorization' => "Bearer #{connection.credential('api_token')}", 'Accept' => 'application/vnd.github+json' }
      end

      def rate_limited(response)
        return unless [403, 429].include?(response.status)
        return unless (reset_at = reset_at(response.headers))

        RateLimited.new(error_message(response), status: response.status, body: response.body, reset_at:)
      end

      def reset_at(headers)
        return Time.current + headers['retry-after'].to_i if headers['retry-after']

        Time.zone.at(headers['x-ratelimit-reset'].to_i) if headers['x-ratelimit-remaining'] == '0'
      end

      def api_error(response)
        ApiError.new(error_message(response), status: response.status, body: response.body)
      end

      def error_message(response)
        response.json['message']
      rescue JSON::ParserError
        response.body
      end
    end
  end
end
