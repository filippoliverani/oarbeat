# frozen_string_literal: true

module Providers
  module Datadog
    class Client
      DEFAULT_SITE = 'datadoghq.com'
      DEFAULT_RETRY_AFTER = 60

      def initialize(connection, http: Providers.http)
        @connection = connection
        @http = http
      end

      def verify # rubocop:disable Naming/PredicateMethod -- contract name shared by every provider client; raises instead of returning false
        get('/api/v1/monitor', page_size: 1).success?
      end

      def monitor(id)
        get("/api/v1/monitor/#{id}").json
      rescue ApiError => e
        raise unless e.status == 404
      end

      private

      attr_reader :connection, :http

      def api_url
        "https://api.#{connection.setting('site', DEFAULT_SITE)}"
      end

      def get(path, params = {})
        raise ApiError.new(connection.host_error, status: nil, body: nil) if connection.host_error

        response = http.get("#{api_url}#{path}", headers:, params:)
        return response if response.success?

        raise rate_limited(response) || api_error(response)
      end

      def headers
        { 'DD-API-KEY' => connection.credential('api_key').to_s,
          'DD-APPLICATION-KEY' => connection.credential('app_key').to_s,
          'Accept' => 'application/json' }
      end

      def rate_limited(response)
        return unless response.status == 429

        reset_at = Time.current + (response.headers['x-ratelimit-reset'] || DEFAULT_RETRY_AFTER).to_i
        RateLimited.new(error_message(response), status: response.status, body: response.body, reset_at:)
      end

      def api_error(response)
        ApiError.new(error_message(response), status: response.status, body: response.body)
      end

      def error_message(response)
        Array(response.json['errors']).join(', ').presence || response.body
      rescue JSON::ParserError
        response.body
      end
    end
  end
end
