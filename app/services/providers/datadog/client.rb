# frozen_string_literal: true

module Providers
  module Datadog
    class Client
      DEFAULT_SITE = 'datadoghq.com'

      def initialize(connection, http: Providers.http)
        @connection = connection
        @http = http
      end

      def verify # rubocop:disable Naming/PredicateMethod -- contract name shared by every provider client; raises instead of returning false
        get('/api/v1/monitor', page_size: 1).success?
      end

      def monitor(id)
        get("/api/v1/monitor/#{id}").json
      rescue ApiError::NotFound
        nil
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

        raise ErrorResponse.new(response).error
      end

      def headers
        { 'DD-API-KEY' => connection.credential('api_key').to_s,
          'DD-APPLICATION-KEY' => connection.credential('app_key').to_s,
          'Accept' => 'application/json' }
      end
    end
  end
end
