# frozen_string_literal: true

require 'test_helper'

module Providers
  module Github
    class PollerTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength -- one test class for the poller's pull request and compare phases
      include ActiveJob::TestHelper

      API = 'https://api.github.com/repos/acme/shop'
      OTHER_API = 'https://api.github.com/repos/acme/api'

      setup do
        @connection = ProviderConnection.create!(
          provider: 'github', enabled: true, settings: { 'repo' => 'acme/shop' }, credentials: { 'api_token' => 't' }
        )
      end

      test 'a poll emits pull request, commits and review events for pull requests updated since the watermark ' \
           'and stops at older ones' do
        stub_pull_request_page

        envelopes = poll(since: Time.utc(2026, 12, 7))

        assert_equal %w[pull_request pull_request_commits pull_request_review pull_request_reviews_polled
                        pull_request_files], envelopes.pluck(:event_type)
        assert_equal ["#{API}/pulls", "#{API}/pulls/41", "#{API}/pulls/41/commits", "#{API}/pulls/41/reviews",
                      "#{API}/pulls/41/files"], fake_http.requests.map(&:first)
      end

      test 'an open pull request emits the line stats of its files with its head commit' do
        stub_pull_request_page

        files = poll(since: Time.utc(2026, 12, 7)).find { it[:event_type] == 'pull_request_files' }

        assert_equal [[{ 'filename' => 'app/models/order.rb', 'additions' => 40, 'deletions' => 10 }],
                      { 'id' => 1041, 'number' => 41, 'head_sha' => 'head41', 'updated_at' => '2026-12-08T10:00:00Z' }],
                     [files[:payload]['files'], files[:payload]['pull_request']]
      end

      test 'a pull request closed without a merge emits no file stats' do
        stub_pull_request_page(state: 'closed')

        envelopes = poll(since: Time.utc(2026, 12, 7))

        assert_not_includes envelopes.pluck(:event_type), 'pull_request_files'
        assert_not_includes fake_http.requests.map(&:first), "#{API}/pulls/41/files"
      end

      test 'a merged pull request also emits the line stats of each of its files' do
        stub_pull_request_page(merged_at: '2026-12-08T09:00:00Z')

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

      test 'compares each deploy with the previous deploy of the same service' do
        fake_http.stub_get("#{API}/pulls", body: [])
        fake_http.stub_get("#{API}/compare/aaa...ccc", body: { 'commits' => [{ 'sha' => 'ccc' }] })
        deploy('v1', sha: 'aaa', at: Time.utc(2026, 12, 1), service: 'api')
        deploy('v2', sha: 'bbb', at: Time.utc(2026, 12, 2), service: 'web')
        deploy('v3', sha: 'ccc', at: Time.utc(2026, 12, 3), service: 'api')

        poll(since: Time.utc(2026, 12, 7))

        assert_equal ["#{API}/compare/aaa...ccc"], fake_http.requests.map(&:first).grep(/compare/)
      end

      test 'the compare phase covers deployments older than the poll watermark' do
        fake_http.stub_get("#{API}/pulls", body: [])
        fake_http.stub_get("#{API}/compare/aaa...bbb", body: { 'commits' => [{ 'sha' => 'bbb' }] })
        deploy('v1', sha: 'aaa', at: 20.days.ago)
        deploy('v2', sha: 'bbb', at: 19.days.ago)

        envelopes = poll(since: 1.hour.ago)

        assert_equal %w[compare:v1:root compare:v2:aaa], envelopes.pluck(:external_id)
      end

      test 'a deploy whose expired compare event was deleted is not compared again' do
        fake_http.stub_get("#{API}/pulls", body: [])
        fake_http.stub_get("#{API}/compare/aaa...bbb", body: { 'commits' => [{ 'sha' => 'bbb' }] })
        travel_to 91.days.ago do
          deploy('v1', sha: 'aaa', at: 2.hours.ago)
          deploy('v2', sha: 'bbb', at: 1.hour.ago)
          perform_enqueued_jobs { poll(since: 1.day.ago) }
        end
        expire_and_clear_events
        fake_http.requests.clear

        assert_empty poll(since: 1.hour.ago)
        assert_equal ["#{API}/pulls"], fake_http.requests.map(&:first)
      end

      test 'a deploy stored over 90 days ago and never linked is still compared' do
        fake_http.stub_get("#{API}/pulls", body: [])
        travel_to(91.days.ago) { deploy('v1', sha: 'aaa', at: 1.hour.ago) }

        assert_equal %w[compare:v1:root], poll(since: 1.hour.ago).pluck(:external_id)
      end

      test 'a deploy linked over 90 days ago is compared again when a backfill stores the deploy before it' do
        fake_http.stub_get("#{API}/pulls", body: [])
        fake_http.stub_get("#{API}/compare/aaa...bbb", body: { 'commits' => [{ 'sha' => 'aab' }, { 'sha' => 'bbb' }] })
        travel_to 91.days.ago do
          deploy('v2', sha: 'bbb', at: 1.hour.ago)
          perform_enqueued_jobs { poll(since: 1.day.ago) }
        end
        expire_and_clear_events
        deploy('v1', sha: 'aaa', at: 92.days.ago)

        assert_equal %w[compare:v1:root compare:v2:aaa], poll(since: 1.hour.ago).pluck(:external_id)
      end

      test 'a deploy that gets its commit over 90 days late takes its commits back from the deploy after it' do
        fake_http.stub_get("#{API}/pulls", body: [])
        fake_http.stub_get("#{API}/compare/aaa...ccc", body: { 'commits' => [{ 'sha' => 'bbb' }, { 'sha' => 'ccc' }] })
        fake_http.stub_get("#{API}/compare/aaa...bbb", body: { 'commits' => [{ 'sha' => 'bbb' }] })
        travel_to 91.days.ago do
          deploy('v1', sha: 'aaa', at: 3.hours.ago)
          deploy('v2', sha: nil, at: 2.hours.ago)
          deploy('v3', sha: 'ccc', at: 1.hour.ago)
          perform_enqueued_jobs { poll(since: 1.day.ago) }
        end
        expire_and_clear_events
        Deployment.find_by!(external_id: 'v2').update!(commit_sha: 'bbb')

        perform_enqueued_jobs { poll(since: 1.hour.ago) }

        assert_equal({ 'aaa' => 'v1', 'bbb' => 'v2', 'ccc' => 'v3' },
                     Commit.includes(:deployment).to_h { [it.sha, it.deployment.external_id] })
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

      test 'polls the pull requests of every tracked repository' do
        track 'acme/api, acme/shop'
        stub_pull_request_page
        fake_http.stub_get("#{OTHER_API}/pulls", body: [pull(7, updated_at: '2026-12-08T11:00:00Z'),
                                                        pull(6, updated_at: '2026-12-01T11:00:00Z')])
        fake_http.stub_get("#{OTHER_API}/pulls/7", body: pull(7, updated_at: '2026-12-08T11:00:00Z'))
        %w[commits reviews files].each { fake_http.stub_get("#{OTHER_API}/pulls/7/#{it}", body: []) }

        details = poll(since: Time.utc(2026, 12, 7)).select { it[:event_type] == 'pull_request' }

        assert_equal(%w[acme/api acme/shop], details.map { it[:payload]['repository']['full_name'] })
      end

      test 'a repository or an environment listed twice is polled once' do
        track 'acme/shop, Acme/Shop'
        deploy_from 'production, production'
        fake_http.stub_get("#{API}/pulls", body: [])
        stub_deployments 'production'

        Timeout.timeout(5) { poll(since: Time.utc(2026, 12, 7)) }

        assert_equal ["#{API}/pulls", "#{API}/deployments"], fake_http.requests.map(&:first)
      end

      test 'resumes a backfill from a cursor saved before repositories became a list' do
        track 'acme/shop, acme/api'
        fake_http.stub_get("#{API}/pulls", body: [])
        fake_http.stub_get("#{OTHER_API}/pulls", body: [])

        poll(since: Time.utc(2026, 12, 7), cursor: { 'phase' => 'pulls', 'page' => 2 })

        assert_equal([["#{API}/pulls", 2], ["#{OTHER_API}/pulls", 1]],
                     fake_http.requests.map { |url, _headers, params| [url, params[:page]] })
      end

      test 'polls deployments of each deploy environment created since the last sync' do
        deploy_from 'api-production, web-production'
        fake_http.stub_get("#{API}/pulls", body: [])
        stub_deployments 'api-production', github_fixture('deployment').merge('id' => 11),
                         github_fixture('deployment').merge('id' => 10, 'created_at' => '2026-12-05T23:59:00Z')
        stub_deployments 'web-production', github_fixture('deployment').merge('id' => 12)
        fake_http.stub_get("#{API}/deployments/11/statuses", body: [status(111, 'success')])
        fake_http.stub_get("#{API}/deployments/12/statuses", body: [status(121, 'failure')])

        envelopes = poll(since: Time.utc(2026, 12, 7))

        assert_equal %w[poll:deployment_status:111 poll:deployment_status:121], envelopes.pluck(:external_id)
        assert_equal('acme/shop', envelopes.first[:payload].dig('repository', 'full_name'))
      end

      test 'reads the deploy result of a deployment that has since gone inactive' do
        deploy_from 'production'
        fake_http.stub_get("#{API}/pulls", body: [])
        stub_deployments 'production', github_fixture('deployment')
        fake_http.stub_get("#{API}/deployments/8613270940/statuses", body: github_fixture('deployment_statuses'))

        envelopes = poll(since: Time.utc(2026, 12, 7))

        assert_equal ['poll:deployment_status:25032622916'], envelopes.pluck(:external_id)
      end

      test 'skips the deployments phase when no deploy environment is set' do
        fake_http.stub_get("#{API}/pulls", body: [])

        poll(since: Time.utc(2026, 12, 7))

        assert_equal ["#{API}/pulls"], fake_http.requests.map(&:first)
      end

      test 'compares a deploy in the repository it belongs to' do
        track 'acme/shop, acme/api'
        fake_http.stub_get("#{API}/pulls", body: [])
        fake_http.stub_get("#{OTHER_API}/pulls", body: [])
        fake_http.stub_get("#{OTHER_API}/compare/aaa...bbb", body: { 'commits' => [{ 'sha' => 'bbb' }] })
        deploy('v1', sha: 'aaa', at: Time.utc(2026, 12, 1), repository: 'acme/api')
        deploy('v2', sha: 'bbb', at: Time.utc(2026, 12, 2), repository: 'acme/api')

        poll(since: Time.utc(2026, 12, 7))

        assert_equal ["#{OTHER_API}/compare/aaa...bbb"], fake_http.requests.map(&:first).grep(/compare/)
      end

      test "a poll emits one commit checks event for each open pull request's head commit, " \
           'with its check runs and statuses, and none for merged ones' do
        fake_http.stub_get("#{API}/pulls", body: [])
        open_pull_request(1, head_sha: 'h1')
        PullRequest.create!(external_id: 'pr-2', number: 2, state: 'merged', head_sha: 'h2')
        stub_checks('h1')

        checks = poll(since: Time.utc(2026, 12, 7)).select { it[:event_type] == 'commit_checks' }

        assert_equal [{ 'sha' => 'h1',
                        'check_runs' => [{ 'id' => 7, 'name' => 'test', 'status' => 'completed',
                                           'conclusion' => 'failure', 'started_at' => '2026-12-08T10:00:00Z',
                                           'completed_at' => '2026-12-08T10:05:00Z' }],
                        'statuses' => [{ 'id' => 8, 'context' => 'ci/lint', 'state' => 'success',
                                         'updated_at' => '2026-12-08T10:03:00Z' }] }],
                     checks.pluck(:payload)
      end

      test 'polling twice with unchanged CI results ingests nothing new' do
        fake_http.stub_get("#{API}/pulls", body: [])
        open_pull_request(1, head_sha: 'h1')
        stub_checks('h1')
        poll(since: Time.utc(2026, 12, 7))

        assert_no_difference -> { ProviderEvent.count } do
          poll(since: Time.utc(2026, 12, 7))
        end
      end

      test 'a token that cannot read check runs still gets the statuses and the poll does not fail' do
        fake_http.stub_get("#{API}/pulls", body: [])
        open_pull_request(1, head_sha: 'h1')
        stub_checks('h1', check_runs_status: 403)

        checks = poll(since: Time.utc(2026, 12, 7)).find { it[:event_type] == 'commit_checks' }

        assert_equal [[], ['ci/lint']], [checks[:payload]['check_runs'], checks[:payload]['statuses'].pluck('context')]
      end

      test 'a token that cannot read commit statuses still gets the check runs and the poll does not fail' do
        fake_http.stub_get("#{API}/pulls", body: [])
        open_pull_request(1, head_sha: 'h1')
        stub_checks('h1', statuses_status: 403)

        checks = poll(since: Time.utc(2026, 12, 7)).find { it[:event_type] == 'commit_checks' }

        assert_equal [['test'], []], [checks[:payload]['check_runs'].pluck('name'), checks[:payload]['statuses']]
      end

      test 'a head commit GitHub cannot resolve emits no event and does not fail the poll' do
        fake_http.stub_get("#{API}/pulls", body: [])
        open_pull_request(1, head_sha: 'h1')
        stub_checks('h1', check_runs_status: 422, statuses_status: 422)

        envelopes = poll(since: Time.utc(2026, 12, 7))

        assert_empty(envelopes.select { it[:event_type] == 'commit_checks' })
      end

      test 'a rate limit on check runs is raised' do
        fake_http.stub_get("#{API}/pulls", body: [])
        open_pull_request(1, head_sha: 'h1')
        fake_http.stub_get("#{API}/commits/h1/check-runs",
                           status: 403, body: { 'message' => 'API rate limit exceeded' },
                           headers: { 'X-RateLimit-Remaining' => '0', 'X-RateLimit-Reset' => '1796000000' })

        assert_raises(RateLimited) { poll(since: Time.utc(2026, 12, 7)) }
      end

      test 'a failed status call still ingests the deploy commits of the same poll' do
        fake_http.stub_get("#{API}/pulls", body: [])
        fake_http.stub_get("#{API}/compare/aaa...bbb", body: { 'commits' => [{ 'sha' => 'bbb' }] })
        deploy('v1', sha: 'aaa', at: Time.utc(2026, 12, 1))
        deploy('v2', sha: 'bbb', at: Time.utc(2026, 12, 2))
        open_pull_request(1, head_sha: 'h1')
        stub_checks('h1', statuses_status: 500)

        assert_raises(ApiError) { poll(since: Time.utc(2026, 12, 7)) }
        assert_equal 2, ProviderEvent.where(event_type: 'deployment_commits').count
      end

      test 'with several tracked repositories, a deploy and a pull request naming none are not looked up' do
        track 'acme/shop, acme/api'
        fake_http.stub_get("#{API}/pulls", body: [])
        fake_http.stub_get("#{OTHER_API}/pulls", body: [])
        deploy('v1', sha: 'aaa', at: Time.utc(2026, 12, 1))
        open_pull_request(1, head_sha: 'h1')

        assert_empty poll(since: Time.utc(2026, 12, 7))
        assert_equal ["#{API}/pulls", "#{OTHER_API}/pulls"], fake_http.requests.map(&:first)
      end

      test 'reads the next page of pull requests while the last one was updated since the watermark' do
        listed = pull(41, updated_at: '2026-12-08T10:00:00Z')
        fake_http.stub_get("#{API}/pulls", params: pulls_params(page: 1), body: [listed])
        fake_http.stub_get("#{API}/pulls", params: pulls_params(page: 2), body: [])
        fake_http.stub_get("#{API}/pulls/41", body: listed)
        %w[commits reviews files].each { fake_http.stub_get("#{API}/pulls/41/#{it}", body: []) }

        poll(since: Time.utc(2026, 12, 7))

        assert_equal([1, 2], requested_pages("#{API}/pulls"))
      end

      test 'reads the next page of deployments after a full one' do
        deploy_from 'production'
        fake_http.stub_get("#{API}/pulls", body: [])
        full_page = Array.new(100) { github_fixture('deployment').merge('id' => 11) }
        stub_deployments('production', *full_page)
        fake_http.stub_get("#{API}/deployments", params: { environment: 'production', per_page: 100, page: 2 },
                                                 body: [])
        fake_http.stub_get("#{API}/deployments/11/statuses", body: [])

        poll(since: Time.utc(2026, 12, 7))

        assert_equal([1, 2], requested_pages("#{API}/deployments"))
      end

      private

      attr_reader :connection

      def pulls_params(page:)
        { state: 'all', sort: 'updated', direction: 'desc', per_page: 100, page: }
      end

      def requested_pages(url)
        fake_http.requests.filter_map { |requested, _headers, params| params[:page] if requested == url }
      end

      def expire_and_clear_events
        ProviderEvent.find_each { it.update!(created_at: 91.days.ago) }
        ProviderEvent.expired.delete_all
      end

      def open_pull_request(number, head_sha:)
        PullRequest.create!(external_id: "pr-#{number}", number:, state: 'open', head_sha:)
      end

      def stub_checks(sha, check_runs_status: 200, statuses_status: 200)
        fake_http.stub_get("#{API}/commits/#{sha}/check-runs",
                           status: check_runs_status, body: { 'total_count' => 1, 'check_runs' => [check_run] })
        fake_http.stub_get("#{API}/commits/#{sha}/status",
                           status: statuses_status,
                           body: { 'state' => 'success', 'total_count' => 1, 'statuses' => [commit_status] })
      end

      def check_run
        { 'id' => 7, 'name' => 'test', 'status' => 'completed', 'conclusion' => 'failure',
          'started_at' => '2026-12-08T10:00:00Z', 'completed_at' => '2026-12-08T10:05:00Z', 'app' => { 'id' => 1 } }
      end

      def commit_status
        { 'id' => 8, 'context' => 'ci/lint', 'state' => 'success', 'created_at' => '2026-12-08T10:01:00Z',
          'updated_at' => '2026-12-08T10:03:00Z' }
      end

      def deploy_from(environments)
        connection.update!(settings: connection.settings.merge('deploy_environments' => environments))
      end

      def stub_deployments(environment, *deployments)
        fake_http.stub_get("#{API}/deployments", params: { environment:, per_page: 100, page: 1 }, body: deployments)
      end

      def status(id, state)
        { 'id' => id, 'state' => state, 'created_at' => '2026-12-08T10:07:00Z' }
      end

      def github_fixture(name)
        JSON.parse(file_fixture("providers/github/#{name}.json").read)
      end

      def track(repositories)
        connection.update!(settings: { 'repo' => repositories })
      end

      def poll(since:, cursor: nil)
        poller = Poller.new(connection)
        [].tap do |envelopes|
          poller.each_page(since:, cursor:) do |page, _next_cursor|
            poller.ingest_page(page)
            envelopes.concat(page)
          end
        end
      end

      def stub_pull_request_page(merged_at: nil, state: 'open')
        listed = pull(41, updated_at: '2026-12-08T10:00:00Z').merge('merged_at' => merged_at, 'state' => state)
        fake_http.stub_get("#{API}/pulls", body: [listed, pull(40, updated_at: '2026-12-01T10:00:00Z')])
        fake_http.stub_get("#{API}/pulls/41",
                           body: pull(41, updated_at: '2026-12-08T10:00:00Z').merge('additions' => 12))
        fake_http.stub_get("#{API}/pulls/41/commits", body: [{ 'sha' => 'c41', 'commit' => { 'message' => 'Add' } }])
        fake_http.stub_get("#{API}/pulls/41/reviews", body: [review_on(41)])
        fake_http.stub_get("#{API}/pulls/41/files", body: [{ 'filename' => 'app/models/order.rb', 'additions' => 40,
                                                             'deletions' => 10, 'patch' => '@@' }])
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

      def deploy(external_id, sha:, at:, is_rollback: false, **)
        Deployment.create!(external_id:, commit_sha: sha, deployed_at: at, is_rollback:, status: 'succeeded', **)
      end
    end
  end
end
