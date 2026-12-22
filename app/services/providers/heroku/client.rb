# frozen_string_literal: true

module Providers
  module Heroku
    class Client
      API_URL = 'https://api.heroku.com'
      FIRST_RELEASES = 'version ..; order=desc,max=100'
      DEFAULT_RETRY_AFTER = 60

      def initialize(connection, http: Providers.http)
        @connection = connection
        @http = http
      end

      def verify # rubocop:disable Naming/PredicateMethod -- contract name shared by every provider client; raises instead of returning false
        Apps.new(connection).names.each { get(app_path(it)) }.any?
      end

      def releases(app:, range: nil)
        response = get("#{app_path(app)}/releases", 'Range' => range || FIRST_RELEASES)
        [response.json, response.headers['next-range']]
      end

      def release(app:, id:)
        get("#{app_path(app)}/releases/#{id}").json
      end

      def slug_commit(app:, slug_id:)
        get("#{app_path(app)}/slugs/#{slug_id}").json['commit']
      rescue ApiError => e
        raise unless e.status == 404
      end

      private

      attr_reader :connection, :http

      def app_path(app)
        "/apps/#{app}"
      end

      def get(path, extra_headers = {})
        response = http.get("#{API_URL}#{path}", headers: headers.merge(extra_headers))
        return response if response.success?

        raise rate_limited(response) || api_error(response)
      end

      def headers
        { 'Authorization' => "Bearer #{connection.credential('api_token')}",
          'Accept' => 'application/vnd.heroku+json; version=3' }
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
        response.json['message']
      rescue JSON::ParserError
        response.body
      end
    end
  end
end
