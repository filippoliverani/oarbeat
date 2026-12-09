# frozen_string_literal: true

require 'test_helper'

module Providers
  module Github
    class ClientTest < ActiveSupport::TestCase
      PULLS = 'https://api.github.com/repos/acme/shop/pulls'

      test 'a primary rate-limit response raises RateLimited with the reset time from x-ratelimit-reset' do
        fake_http.stub_get(PULLS, status: 403, body: { 'message' => 'API rate limit exceeded' },
                                  headers: { 'X-RateLimit-Remaining' => '0', 'X-RateLimit-Reset' => '1796000000' })

        error = assert_raises(RateLimited) { client.pull_requests(page: 1) }

        assert_equal Time.utc(2026, 11, 30, 0, 53, 20), error.reset_at
      end

      test 'a secondary rate-limit response with retry-after raises RateLimited' do
        freeze_time
        fake_http.stub_get(PULLS, status: 403, body: { 'message' => 'You have exceeded a secondary rate limit' },
                                  headers: { 'Retry-After' => '60' })

        error = assert_raises(RateLimited) { client.pull_requests(page: 1) }

        assert_equal 1.minute.from_now, error.reset_at
      end

      private

      def client
        Client.new(ProviderConnection.new(provider: 'github', settings: { 'repo' => 'acme/shop' }), http: fake_http)
      end
    end
  end
end
