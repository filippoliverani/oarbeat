# frozen_string_literal: true

require 'test_helper'

module Providers
  module Datadog
    class ClientTest < ActiveSupport::TestCase
      API = 'https://api.datadoghq.com/api/v1'

      test 'verify fails when Datadog accepts the API key but rejects the application key' do
        fake_http.stub_get("#{API}/validate", body: { 'valid' => true })
        fake_http.stub_get("#{API}/monitor", status: 403, body: { 'errors' => ['Forbidden'] },
                                             params: { page_size: 1 })

        error = assert_raises(ApiError) { client.verify }

        assert_equal 403, error.status
      end

      test 'a stored site that is not a Datadog site sends no request, so the keys never leave' do
        connection = ProviderConnection.new(provider: 'datadog', settings: { 'site' => 'attacker.example' },
                                            credentials: { 'api_key' => 'k', 'app_key' => 'a' })

        assert_raises(ApiError) { Client.new(connection, http: fake_http).verify }

        assert_empty fake_http.requests
      end

      test 'a rate-limit response raises RateLimited with the reset time from x-ratelimit-reset' do
        freeze_time
        fake_http.stub_get("#{API}/monitor/7", status: 429, body: { 'errors' => ['Rate limit exceeded'] },
                                               headers: { 'X-RateLimit-Reset' => '30' })

        error = assert_raises(RateLimited) { client.monitor(7) }

        assert_equal ['Rate limit exceeded', 30.seconds.from_now], [error.message, error.reset_at]
      end

      private

      def client
        Client.new(ProviderConnection.new(provider: 'datadog', credentials: { 'api_key' => 'k', 'app_key' => 'wrong' }),
                   http: fake_http)
      end
    end
  end
end
