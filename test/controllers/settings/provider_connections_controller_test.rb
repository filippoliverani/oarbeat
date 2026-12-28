# frozen_string_literal: true

require 'test_helper'

module Settings
  class ProviderConnectionsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test class per controller, one test per Settings action
    test 'saving credentials stores them and does not echo them back in the edit page' do
      sign_in

      patch settings_provider_connection_path('github'), params: {
        provider_connection: {
          enabled: '1',
          credentials: { api_token: 'ghp_secret_token', webhook_secret: 'whsec_secret_shared' },
          settings: { repo: 'acme/shop' }
        }
      }
      get edit_settings_provider_connection_path('github')

      assert_equal({ 'api_token' => 'ghp_secret_token', 'webhook_secret' => 'whsec_secret_shared' },
                   ProviderConnection.find_by!(provider: 'github').credentials)
      assert_response :success
      assert_no_match(/ghp_secret_token|whsec_secret/, response.body)
    end

    test 'the edit form names a saved key by its last four characters and a saved secret not at all' do
      sign_in
      ProviderConnection.create!(provider: 'github', enabled: true, settings: { repo: 'acme/shop' },
                                 credentials: { 'api_token' => 'ghp_secret_token',
                                                'webhook_secret' => 'whsec_secret_shared' })

      get edit_settings_provider_connection_path('github')

      assert_select '#github_api_token_hint', text: /Saved, ending in oken\. Leave empty to keep it\./
      assert_select '#github_webhook_secret_hint', text: /Saved\. Leave empty to keep it\./
      assert_no_match(/ghp_secret_t|whsec/, response.body)
    end

    test 'test connection reports success when the provider answers 200' do
      sign_in
      connect_github
      fake_http.stub_get('https://api.github.com/repos/acme/shop', body: { full_name: 'acme/shop' })

      post test_settings_provider_connection_path('github')

      assert_response :success
      assert_select 'turbo-frame#test_result_github', text: /Connected/
      assert_equal 'Bearer ghp_secret_token', fake_http.requests.sole[1]['Authorization']
    end

    test 'test connection reports the provider error on 401' do
      sign_in
      connect_github
      fake_http.stub_get('https://api.github.com/repos/acme/shop', status: 401, body: { message: 'Bad credentials' })

      post test_settings_provider_connection_path('github')

      assert_response :success
      assert_select 'turbo-frame#test_result_github', text: /GitHub answered 401: Bad credentials/
    end

    test 'test connection on a stored site outside the Datadog list shows only the reason' do
      sign_in
      ProviderConnection.new(provider: 'datadog', enabled: true, settings: { 'site' => 'attacker.example' })
                        .save!(validate: false)

      post test_settings_provider_connection_path('datadog')

      assert_response :success
      assert_select 'turbo-frame#test_result_datadog', text: /\A\s*The Datadog site must be one of Datadog's own/
    end

    test 'replay enqueues a replay for that provider' do
      sign_in

      post replay_settings_provider_connection_path('heroku'), params: { scope: 'all' }

      assert_redirected_to settings_provider_connections_path
      assert_enqueued_with job: ReplayProviderEventsJob, args: %w[heroku all]
    end

    test 'sync now during a running backfill enqueues no poll and says the sync was skipped' do
      sign_in
      connect_github.update!(backfill_started_at: 1.hour.ago)

      post sync_settings_provider_connection_path('github')

      assert_redirected_to settings_provider_connections_path
      assert_no_enqueued_jobs only: PollProviderJob
      assert_equal 'Backfill running; sync skipped', flash[:notice]
    end

    test 'sync now with no backfill running enqueues a poll' do
      sign_in
      connect_github

      post sync_settings_provider_connection_path('github')

      assert_redirected_to settings_provider_connections_path
      assert_enqueued_with job: PollProviderJob, args: %w[github]
      assert_equal 'Sync started', flash[:notice]
    end

    test 'sync now on a disabled connection enqueues no poll and asks to enable it' do
      sign_in
      connect_github.update!(enabled: false)

      post sync_settings_provider_connection_path('github')

      assert_redirected_to settings_provider_connections_path
      assert_no_enqueued_jobs only: PollProviderJob
      assert_equal 'Enable the GitHub connection first', flash[:alert]
    end

    test 'a refused sync shows its reason as an alert' do
      sign_in
      connect_github.update!(enabled: false)

      post sync_settings_provider_connection_path('github')
      follow_redirect!

      assert_select '[role=alert]', text: 'Enable the GitHub connection first'
    end

    test 'a started sync shows as a status, not an alert' do
      sign_in
      connect_github

      post sync_settings_provider_connection_path('github')
      follow_redirect!

      assert_select '[role=status]', text: 'Sync started'
      assert_select '[role=alert]', count: 0
    end

    test 'sync now for a provider that has no poller enqueues no poll' do
      sign_in
      ProviderConnection.create!(provider: 'jira', enabled: true)
      Rails.application.config.x.poller_for = ->(_connection) {}

      post sync_settings_provider_connection_path('jira')

      assert_redirected_to settings_provider_connections_path
      assert_no_enqueued_jobs only: PollProviderJob
    end

    test 'start backfill with a date enqueues a backfill that reads its first page from that day' do
      sign_in
      poller = FakePoller.new(connect_github)
      Rails.application.config.x.poller_for = ->(_connection) { poller }

      post backfill_settings_provider_connection_path('github'), params: { since: '2026-11-04' }
      perform_enqueued_jobs only: BackfillProviderJob

      assert_redirected_to settings_provider_connections_path
      assert_equal Time.utc(2026, 11, 4), poller.asked_since.first
    end

    test 'start backfill without a date enqueues nothing and asks for one' do
      sign_in
      connect_github

      post backfill_settings_provider_connection_path('github'), params: { since: '' }

      assert_redirected_to settings_provider_connections_path
      assert_no_enqueued_jobs only: BackfillProviderJob
      assert_equal 'Pick a start date', flash[:alert]
    end

    test 'start backfill on a disabled connection enqueues nothing and asks to enable it' do
      sign_in
      connect_github.update!(enabled: false)

      post backfill_settings_provider_connection_path('github'), params: { since: '2026-11-04' }

      assert_redirected_to settings_provider_connections_path
      assert_no_enqueued_jobs only: BackfillProviderJob
      assert_equal 'Enable the GitHub connection first', flash[:alert]
    end

    test 'changing the excluded logins enqueues a review stats refresh' do
      sign_in
      connect_github

      patch settings_provider_connection_path('github'), params: {
        provider_connection: {
          enabled: '1', credentials: { api_token: '', webhook_secret: '' },
          settings: { repo: 'acme/shop', excluded_logins: 'renovate-helper' }
        }
      }

      assert_enqueued_jobs 1, only: RefreshReviewStatsJob
    end

    test 'saving a Jira site URL that is not https stores nothing and says it must start with https://' do
      sign_in
      ProviderConnection.create!(provider: 'jira', enabled: true,
                                 settings: { 'site_url' => 'https://acme.atlassian.net' },
                                 credentials: { 'api_token' => 'jira-old-token-a1b2' })

      patch settings_provider_connection_path('jira'), params: {
        provider_connection: {
          enabled: '1', credentials: { api_token: 'jira-new-token-9f3k' },
          settings: { site_url: 'http://acme.atlassian.net' }
        }
      }
      stored = ProviderConnection.find_by!(provider: 'jira')

      assert_equal [422, 'https://acme.atlassian.net', 'jira-old-token-a1b2'],
                   [response.status, stored.setting('site_url'), stored.credential('api_token')]
      assert_select 'p', 'The Jira site URL must start with https://'
      assert_no_match(/9f3k/, response.body)
    end

    test 'moving Jira to another site drops the credentials saved for the old one and keeps the webhook secret' do
      sign_in
      connect_jira

      patch settings_provider_connection_path('jira'), params: {
        provider_connection: {
          enabled: '1', credentials: { email: '', api_token: '', webhook_secret: '' },
          settings: { site_url: 'https://other.atlassian.net' }
        }
      }
      stored = ProviderConnection.find_by!(provider: 'jira')

      assert_equal ['https://other.atlassian.net', { 'webhook_secret' => 'jira-webhook-secret' }],
                   [stored.setting('site_url'), stored.credentials]
    end

    test 'the Jira row says what its backfill fetches' do
      sign_in
      connect_jira

      get settings_provider_connections_path

      assert_select '#jira_backfill_hint',
                    text: 'Fetches the issues updated since this date, with their status history.'
    end

    test 'moving Jira to another site with new credentials in the same save stores the new ones' do
      sign_in
      connect_jira

      patch settings_provider_connection_path('jira'), params: {
        provider_connection: {
          enabled: '1', credentials: { email: 'ops@example.com', api_token: 'jira-new-token-9f3k', webhook_secret: '' },
          settings: { site_url: 'https://other.atlassian.net' }
        }
      }

      assert_equal({ 'email' => 'ops@example.com', 'api_token' => 'jira-new-token-9f3k',
                     'webhook_secret' => 'jira-webhook-secret' },
                   ProviderConnection.find_by!(provider: 'jira').credentials)
    end

    test 'a Jira site URL outside atlassian.net stores nothing' do
      sign_in
      connect_jira

      patch settings_provider_connection_path('jira'), params: {
        provider_connection: {
          enabled: '1', credentials: { api_token: 'jira-new-token-9f3k' },
          settings: { site_url: 'https://acme.atlassian.net.attacker.example' }
        }
      }
      stored = ProviderConnection.find_by!(provider: 'jira')

      assert_equal [422, 'https://acme.atlassian.net', 'jira-old-token-a1b2'],
                   [response.status, stored.setting('site_url'), stored.credential('api_token')]
      assert_select '#jira_site_url_error'
    end

    test 'a Datadog site that is not on the Datadog list stores nothing' do
      sign_in
      ProviderConnection.create!(provider: 'datadog', enabled: true, settings: { 'site' => 'datadoghq.eu' },
                                 credentials: { 'api_key' => 'dd0123456789abcd' })

      patch settings_provider_connection_path('datadog'), params: {
        provider_connection: {
          enabled: '1', credentials: { api_key: 'dd-new-key-9f3k' }, settings: { site: 'attacker.example' }
        }
      }
      stored = ProviderConnection.find_by!(provider: 'datadog')

      assert_equal [422, 'datadoghq.eu', 'dd0123456789abcd'],
                   [response.status, stored.setting('site'), stored.credential('api_key')]
      assert_select '#datadog_site_error'
    end

    test 'a webhook secret under 16 characters is refused with the reason at its field' do
      sign_in
      connect_github

      patch settings_provider_connection_path('github'), params: {
        provider_connection: {
          enabled: '1', credentials: { api_token: '', webhook_secret: 'fifteen-chars-x' },
          settings: { repo: 'acme/shop' }
        }
      }

      assert_equal [422, nil],
                   [response.status, ProviderConnection.find_by!(provider: 'github').credential('webhook_secret')]
      assert_select '#github_webhook_secret_error', 'Use at least 16 characters'
      assert_no_match(/fifteen-chars-x/, response.body)
    end

    test 'a short webhook secret saved before the minimum does not block saving other settings' do
      sign_in
      connection = connect_github
      connection.credentials = connection.credentials.merge('webhook_secret' => 'short')
      connection.save!(validate: false)

      patch settings_provider_connection_path('github'), params: {
        provider_connection: {
          enabled: '1', credentials: { api_token: 'ghp_other_token', webhook_secret: '' },
          settings: { repo: 'acme/api' }
        }
      }

      assert_redirected_to settings_provider_connections_path
      assert_equal 'acme/api', connection.reload.setting('repo')
    end

    test 'index offers a webhook URL only for providers that have a webhook endpoint' do
      sign_in

      get settings_provider_connections_path

      assert_response :success
      assert_equal ['Copy GitHub webhook URL', 'Copy Heroku webhook URL', 'Copy Datadog webhook URL',
                    'Copy Jira webhook URL', 'Copy Qlty webhook URL', 'Copy Deploy webhook URL'],
                   css_select('button[aria-label$="webhook URL"]').pluck('aria-label')
    end

    test 'the Qlty row shows its webhook URL and offers neither Test connection nor Sync now' do # rubocop:disable Minitest/MultipleAssertions -- the URL, the two missing buttons and one button the page can show
      sign_in
      connect_github
      ProviderConnection.create!(provider: 'qlty', enabled: true,
                                 credentials: { 'webhook_token' => 'qlty-shared-token' })

      get settings_provider_connections_path

      assert_includes response.body, 'http://www.example.com/webhooks/qlty'
      assert_select '[aria-label="Test connection for Qlty"]', count: 0
      assert_select '[aria-label="Sync now for Qlty"]', count: 0
      assert_select '[aria-label="Test connection for GitHub"]', count: 1
    end

    test 'the deploy webhook row counts only its own deploys' do
      sign_in
      ProviderConnection.create!(provider: 'deploys', enabled: true)
      { 'heroku' => 1, 'deploys' => 2 }.each do |source, count|
        count.times { Deployment.create!(external_id: "#{source}-#{it}", source:, deployed_at: Time.utc(2026, 12, 1)) }
      end

      get settings_provider_connections_path

      assert_select 'li[aria-labelledby="deploys-title"]', text: /2 deploys stored, from Dec 1, 2026/
    end

    test 'index offers sync now and backfill only on enabled connections' do
      sign_in
      connect_github
      ProviderConnection.create!(provider: 'heroku', enabled: false, settings: { 'app_name' => 'acme-shop' })

      get settings_provider_connections_path

      assert_equal ['Sync now for GitHub', 'Start backfill for GitHub'],
                   css_select('[aria-label^="Sync now"], [aria-label^="Start backfill"]').pluck('aria-label')
    end

    test 'settings require authentication' do
      get settings_provider_connections_path

      assert_redirected_to root_path
    end

    test 'Settings answers 404 to a member, and nothing is saved or enqueued' do
      sign_in_as users(:bob)

      get settings_provider_connections_path
      index_status = response.status
      get edit_settings_provider_connection_path('github')
      edit_status = response.status
      patch settings_provider_connection_path('github'), params: {
        provider_connection: {
          enabled: '1', credentials: { api_token: 'ghp_member_token' }, settings: { repo: 'acme/shop' }
        }
      }
      update_status = response.status
      post test_settings_provider_connection_path('github')
      test_status = response.status
      post replay_settings_provider_connection_path('github')
      replay_status = response.status
      post sync_settings_provider_connection_path('github')
      sync_status = response.status
      post backfill_settings_provider_connection_path('github'), params: { since: '2026-11-04' }
      backfill_status = response.status

      assert_equal [404] * 7,
                   [index_status, edit_status, update_status, test_status, replay_status, sync_status, backfill_status]
      assert_equal 0, ProviderConnection.count
      assert_no_enqueued_jobs
    end

    private

    def sign_in
      sign_in_as User.create!(github_uid: '1001', github_login: 'alice', admin: true)
    end

    def connect_github
      ProviderConnection.create!(
        provider: 'github', enabled: true, credentials: { 'api_token' => 'ghp_secret_token' },
        settings: { 'repo' => 'acme/shop' }
      )
    end

    def connect_jira
      ProviderConnection.create!(
        provider: 'jira', enabled: true, settings: { 'site_url' => 'https://acme.atlassian.net' },
        credentials: { 'email' => 'ops@example.com', 'api_token' => 'jira-old-token-a1b2',
                       'webhook_secret' => 'jira-webhook-secret' }
      )
    end
  end
end
