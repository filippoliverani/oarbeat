# frozen_string_literal: true

module Providers
  module Heroku
    class Client
      API_URL = 'https://api.heroku.com'

      def initialize(connection, http: Providers.http)
        @connection = connection
        @http = http
      end

      def verify # rubocop:disable Naming/PredicateMethod -- contract name shared by every provider client; raises instead of returning false
        Apps.new(connection).names.each { get(app_path(it)) }.any?
      end

      def releases(app:, range:)
        response = get("#{app_path(app)}/releases", 'Range' => range)
        [response.json, response.headers['next-range']]
      end

      def release(app:, id:)
        get("#{app_path(app)}/releases/#{id}").json
      end

      def slug_commit(app:, slug_id:)
        get("#{app_path(app)}/slugs/#{slug_id}").json['commit']
      rescue ApiError::NotFound
        nil
      end

      private

      attr_reader :connection, :http

      def app_path(app)
        "/apps/#{app}"
      end

      def get(path, extra_headers = {})
        response = http.get("#{API_URL}#{path}", headers: headers.merge(extra_headers))
        return response if response.success?

        raise ErrorResponse.new(response).error
      end

      def headers
        { 'Authorization' => "Bearer #{connection.credential('api_token')}",
          'Accept' => 'application/vnd.heroku+json; version=3' }
      end
    end
  end
end
