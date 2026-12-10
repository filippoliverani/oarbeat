# frozen_string_literal: true

require 'test_helper'

module Providers
  module Github
    class PollerTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength -- one test class for the poller's pull request and compare phases
      API = 'https://api.github.com/repos/acme/shop'

      setup do
        @connection = ProviderConnection.create!(
          provider: 'github', enabled: true, settings: { 'repo' => 'acme/shop' }, credentials: { 'api_token' => 't' }
        )
      end

      test 'a poll emits pull request, commits and review events for pull requests updated since the watermark ' \
           'and stops at older ones' do
        stub_pull_request_page

        envelopes = poll(since: Time.utc(2026, 12, 7))

        assert_equal %w[pull_request pull_request_commits pull_request_review pull_request_reviews_polled],
                     envelopes.pluck(:event_type)
        assert_equal ["#{API}/pulls", "#{API}/pulls/41", "#{API}/pulls/41/commits", "#{API}/pulls/41/reviews"],
                     fake_http.requests.map(&:first)
      end

      test 'a merged pull request also emits the line stats of each of its files' do
        stub_pull_request_page(merged_at: '2026-12-08T09:00:00Z')
        fake_http.stub_get("#{API}/pulls/41/files",
                           body: [{ 'filename' => 'app/models/order.rb', 'additions' => 40, 'deletions' => 10,
                                    'patch' => '@@' }])

        files = poll(since: Time.utc(2026, 12, 7)).find { it[:event_type] == 'pull_request_files' }

        assert_equal [{ 'filename' => 'app/models/order.rb', 'additions' => 40, 'deletions' => 10 }],
                     files[:payload]['files']
      end

      test 'polling twice with unchanged data ingests nothing new and makes no follow-up requests' do
        stub_pull_request_page
        poll(since: Time.utc(2026, 12, 7))
        fake_http.requests.clear

        assert_no_difference -> { ProviderEvent.count } do
          poll(since: Time.utc(2026, 12, 7))
        end
        assert_equal ["#{API}/pulls"], fake_http.requests.map(&:first)
      end

      test 'the compare phase emits the commits between two consecutive production deployments ' \
           'and skips rollbacks' do
        fake_http.stub_get("#{API}/pulls", body: [])
        fake_http.stub_get("#{API}/compare/aaa...bbb", body: { 'commits' => [{ 'sha' => 'aab' }, { 'sha' => 'bbb' }] })
        deploy('v1', sha: 'aaa', at: Time.utc(2026, 12, 1))
        deploy('v2', sha: 'bbb', at: Time.utc(2026, 12, 2))
        deploy('v3', sha: 'aaa', at: Time.utc(2026, 12, 3), is_rollback: true)

        envelopes = poll(since: Time.utc(2026, 12, 7))

        expected = [['compare:v1:root', [{ 'sha' => 'aaa' }]],
                    ['compare:v2:aaa', [{ 'sha' => 'aab' }, { 'sha' => 'bbb' }]]]

        assert_equal(expected, envelopes.map { [it[:external_id], it[:payload]['commits']] })
      end

      test 'the compare phase covers deployments older than the poll watermark' do
        fake_http.stub_get("#{API}/pulls", body: [])
        fake_http.stub_get("#{API}/compare/aaa...bbb", body: { 'commits' => [{ 'sha' => 'bbb' }] })
        deploy('v1', sha: 'aaa', at: 20.days.ago)
        deploy('v2', sha: 'bbb', at: 19.days.ago)

        envelopes = poll(since: 1.hour.ago)

        assert_equal %w[compare:v1:root compare:v2:aaa], envelopes.pluck(:external_id)
      end

      test 'a compare GitHub cannot answer ships only the deployed commit and later deployments are still compared' do
        fake_http.stub_get("#{API}/pulls", body: [])
        fake_http.stub_get("#{API}/compare/aaa...fff", status: 404, body: { 'message' => 'Not Found' })
        fake_http.stub_get("#{API}/compare/fff...ccc", body: { 'commits' => [{ 'sha' => 'ccc' }] })
        deploy('v1', sha: 'aaa', at: Time.utc(2026, 12, 1))
        deploy('v2', sha: 'fff', at: Time.utc(2026, 12, 2))
        deploy('v3', sha: 'ccc', at: Time.utc(2026, 12, 3))

        envelopes = poll(since: Time.utc(2026, 12, 7))

        expected = [['compare:v1:root', [{ 'sha' => 'aaa' }]],
                    ['compare:v2:aaa', [{ 'sha' => 'fff' }]],
                    ['compare:v3:fff', [{ 'sha' => 'ccc' }]]]

        assert_equal(expected, envelopes.map { [it[:external_id], it[:payload]['commits']] })
      end

      private

      attr_reader :connection

      def poll(since:)
        poller = Poller.new(connection)
        [].tap do |envelopes|
          poller.each_page(since:) do |page, _next_cursor|
            poller.ingest_page(page)
            envelopes.concat(page)
          end
        end
      end

      def stub_pull_request_page(merged_at: nil)
        fake_http.stub_get("#{API}/pulls", body: [
                             pull(41, updated_at: '2026-12-08T10:00:00Z').merge('merged_at' => merged_at),
                             pull(40, updated_at: '2026-12-01T10:00:00Z')
                           ])
        fake_http.stub_get("#{API}/pulls/41",
                           body: pull(41, updated_at: '2026-12-08T10:00:00Z').merge('additions' => 12))
        fake_http.stub_get("#{API}/pulls/41/commits", body: [{ 'sha' => 'c41', 'commit' => { 'message' => 'Add' } }])
        fake_http.stub_get("#{API}/pulls/41/reviews", body: [review_on(41)])
      end

      def pull(number, updated_at:)
        {
          'id' => 1000 + number, 'number' => number, 'title' => "PR #{number}", 'state' => 'open',
          'user' => { 'login' => 'carol' }, 'head' => { 'ref' => "branch-#{number}", 'sha' => "head#{number}" },
          'created_at' => '2026-11-30T09:00:00Z', 'updated_at' => updated_at
        }
      end

      def review_on(number)
        {
          'id' => 5000 + number, 'user' => { 'login' => 'bob' }, 'state' => 'APPROVED',
          'commit_id' => "head#{number}", 'submitted_at' => '2026-12-08T09:00:00Z'
        }
      end

      def deploy(external_id, sha:, at:, is_rollback: false)
        Deployment.create!(external_id:, commit_sha: sha, deployed_at: at, is_rollback:, status: 'succeeded')
      end
    end
  end
end
