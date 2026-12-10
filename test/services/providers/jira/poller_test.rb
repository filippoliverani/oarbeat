# frozen_string_literal: true

require 'test_helper'

module Providers
  module Jira
    class PollerTest < ActiveSupport::TestCase
      SITE = 'https://acme.atlassian.net'
      SEARCH = "#{SITE}/rest/api/3/search/jql".freeze
      CHANGELOG = "#{SITE}/rest/api/3/issue/OAR-42/changelog".freeze
      NOW = Time.utc(2026, 12, 10, 12)

      setup do
        @connection = ProviderConnection.create!(
          provider: 'jira', enabled: true, settings: { 'site_url' => SITE, 'project_key' => 'OAR' },
          credentials: { 'email' => 'ops@example.com', 'api_token' => 't' }
        )
        travel_to NOW
      end

      test 'a poll asks for issues updated in the last N minutes and follows the next page token' do
        fake_http.stub_get(SEARCH, body: { 'issues' => [], 'nextPageToken' => 'page-2-token' })
        fake_http.stub_get(SEARCH, body: { 'issues' => [] })

        poll(since: NOW - 90.minutes)

        first, second = fake_http.requests.map(&:last)

        assert_equal 'project = "OAR" AND updated >= "-90m" ORDER BY updated ASC', first[:jql]
        assert_not first.key?(:expand)
        assert_equal [nil, 'page-2-token'], [first[:nextPageToken], second[:nextPageToken]]
      end

      test 'a backfill resuming later sends the saved page token with the query that issued it' do
        fake_http.stub_get(SEARCH, body: { 'issues' => [], 'nextPageToken' => 'page-2-token' })
        fake_http.stub_get(SEARCH, body: { 'issues' => [] })
        since = NOW - 90.minutes
        saved_cursor = first_cursor(since:)
        travel 1.hour

        Poller.new(connection).each_page(since:, cursor: saved_cursor) { nil }

        first, *, resumed = fake_http.requests.map(&:last)

        assert_equal [first[:jql], 'page-2-token'], resumed.values_at(:jql, :nextPageToken)
      end

      test 'a polled issue carries its whole changelog, fetched page by page' do
        polled = fixture('issue_polled')
        assigned, in_progress, = polled['changelog']
        fake_http.stub_get(SEARCH, body: { 'issues' => [polled['issue']] })
        fake_http.stub_get(CHANGELOG, params: { startAt: 0, maxResults: 100 },
                                      body: { 'values' => [assigned], 'isLast' => false })
        fake_http.stub_get(CHANGELOG, params: { startAt: 1, maxResults: 100 },
                                      body: { 'values' => [in_progress], 'isLast' => true })

        envelope = poll(since: NOW - 15.minutes).sole
        Normalizer.new.call(ProviderEvent.new(provider: 'jira', event_type: envelope[:event_type],
                                              payload: envelope[:payload]))

        assert_equal %w[10099 10100], envelope[:payload]['changelog'].pluck('id')
        assert_equal Time.utc(2026, 12, 3, 10), Issue.sole.started_at
      end

      test 'an issue already polled at the same updated time costs no changelog request' do
        polled = fixture('issue_polled')
        fake_http.stub_get(SEARCH, body: { 'issues' => [polled['issue']] })
        fake_http.stub_get(CHANGELOG, body: { 'values' => polled['changelog'], 'isLast' => true })

        2.times { poll_and_ingest(since: NOW - 15.minutes) }

        assert_equal(1, fake_http.requests.count { |url, _, _| url == CHANGELOG })
        assert_equal 1, ProviderEvent.where(event_type: 'issue:polled').count
      end

      test 'a rate limit on a changelog request stops the poll with the wait Jira asked for' do
        fake_http.stub_get(SEARCH, body: { 'issues' => [fixture('issue_polled')['issue']] })
        fake_http.stub_get(CHANGELOG, status: 429, headers: { 'Retry-After' => '7' }, body: '')

        error = assert_raises(RateLimited) { poll_and_ingest(since: NOW - 15.minutes) }

        assert_in_delta 7, error.retry_in, 0.5
        assert_equal 0, ProviderEvent.count
      end

      private

      attr_reader :connection

      def poll(since:)
        [].tap do |envelopes|
          Poller.new(connection).each_page(since:) { |page, _next_cursor| envelopes.concat(page) }
        end
      end

      def first_cursor(since:)
        cursors = []
        Poller.new(connection).each_page(since:) { |_page, next_cursor| cursors << next_cursor }
        cursors.first
      end

      def poll_and_ingest(since:)
        poller = Poller.new(connection)
        poller.each_page(since:) { |page, _next_cursor| poller.ingest_page(page) }
      end

      def fixture(name)
        JSON.parse(file_fixture("providers/jira/#{name}.json").read)
      end
    end
  end
end
