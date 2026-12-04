# frozen_string_literal: true

require 'test_helper'

module Settings
  class ProviderConnectionsControllerTest < ActionDispatch::IntegrationTest
    test 'saving credentials stores them and does not echo them back in the edit page' do
      sign_in

      patch settings_provider_connection_path('github'), params: {
        provider_connection: {
          enabled: '1',
          credentials: { api_token: 'ghp_secret_token', webhook_secret: 'whsec_secret' },
          settings: { repo: 'acme/shop' }
        }
      }
      get edit_settings_provider_connection_path('github')

      assert_equal({ 'api_token' => 'ghp_secret_token', 'webhook_secret' => 'whsec_secret' },
                   ProviderConnection.find_by!(provider: 'github').credentials)
      assert_response :success
      assert_no_match(/ghp_secret_token|whsec_secret/, response.body)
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

    test 'replay enqueues a replay for that provider' do
      sign_in

      post replay_settings_provider_connection_path('heroku'), params: { scope: 'all' }

      assert_redirected_to settings_provider_connections_path
      assert_enqueued_with job: ReplayProviderEventsJob, args: %w[heroku all]
    end

    test 'index offers a webhook URL only for providers that have a webhook endpoint' do
      sign_in

      get settings_provider_connections_path

      assert_response :success
      assert_select 'button[aria-label="Copy GitHub webhook URL"]'
      assert_select 'button[aria-label$="webhook URL"]', count: 1
    end

    test 'settings require authentication' do
      get settings_provider_connections_path

      assert_redirected_to new_session_path
    end

    private

    def sign_in
      sign_in_as User.create!(github_uid: '1001', github_login: 'alice')
    end

    def connect_github
      ProviderConnection.create!(
        provider: 'github', enabled: true, credentials: { 'api_token' => 'ghp_secret_token' },
        settings: { 'repo' => 'acme/shop' }
      )
    end
  end
end
