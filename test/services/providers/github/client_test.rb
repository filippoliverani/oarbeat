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

      test 'check runs for a commit are read from every page of the latest runs' do
        url = 'https://api.github.com/repos/acme/shop/commits/abc123/check-runs'
        first_page = Array.new(100) { { 'id' => it, 'name' => "check #{it}" } }
        fake_http.stub_get(url, params: { filter: 'latest', per_page: 100, page: 1 },
                                body: { 'total_count' => 101, 'check_runs' => first_page })
        fake_http.stub_get(url, params: { filter: 'latest', per_page: 100, page: 2 },
                                body: { 'total_count' => 101, 'check_runs' => [{ 'id' => 100, 'name' => 'deploy' }] })

        runs = client.check_runs('abc123')

        assert_equal [101, 'deploy'], [runs.size, runs.last['name']]
      end

      test 'statuses for a commit come from the combined status' do
        fake_http.stub_get('https://api.github.com/repos/acme/shop/commits/abc123/status',
                           body: { 'state' => 'failure', 'sha' => 'abc123', 'total_count' => 1,
                                   'statuses' => [{ 'id' => 1, 'context' => 'ci/test', 'state' => 'failure' }] })

        statuses = client.commit_statuses('abc123')

        assert_equal([['ci/test', 'failure']], statuses.map { it.values_at('context', 'state') })
      end

      test 'a client scoped to a repository reads that repository' do
        fake_http.stub_get('https://api.github.com/repos/acme/api/pulls', body: [])

        client.for_repository('acme/api').pull_requests(page: 1)

        assert_equal ['https://api.github.com/repos/acme/api/pulls'], fake_http.requests.map(&:first)
      end

      test 'testing the connection checks every repository' do
        fake_http.stub_get('https://api.github.com/repos/acme/shop', body: {})
        fake_http.stub_get('https://api.github.com/repos/acme/api', status: 404, body: { 'message' => 'Not Found' })

        assert_raises(ApiError) { client(repo: 'acme/shop, acme/api').verify }
      end

      test 'deployments of an environment are read one page at a time' do
        url = 'https://api.github.com/repos/acme/shop/deployments'
        fake_http.stub_get(url, params: { environment: 'production', per_page: 100, page: 2 }, body: [{ 'id' => 7 }])

        assert_equal [{ 'id' => 7 }], client.deployments(environment: 'production', page: 2)
      end

      test 'the statuses of a deployment are read newest first as GitHub returns them' do
        fake_http.stub_get('https://api.github.com/repos/acme/shop/deployments/7/statuses',
                           body: [{ 'id' => 2, 'state' => 'success' }, { 'id' => 1, 'state' => 'queued' }])

        assert_equal(%w[success queued], client.deployment_statuses(7).pluck('state'))
      end

      private

      def client(repo: 'acme/shop')
        Client.new(ProviderConnection.new(provider: 'github', settings: { 'repo' => repo }), http: fake_http)
      end
    end
  end
end
