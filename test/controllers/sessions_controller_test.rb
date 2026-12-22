# frozen_string_literal: true

require 'test_helper'

class SessionsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test class for sign-in, sign-out and session expiry
  setup do
    OmniAuth.config.test_mode = true
    OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
      provider: 'github',
      uid: '1001',
      info: { nickname: 'alice', name: 'Alice', image: 'https://avatars.githubusercontent.com/u/1001' },
      credentials: { token: 'gho_alice' }
    )
  end

  teardown do
    OmniAuth.config.mock_auth.delete(:github)
    OmniAuth.config.test_mode = false
  end

  test 'callback for an active org member creates a session and redirects to root' do
    fake_http.stub_get('https://api.github.com/user/memberships/orgs/acme', body: { state: 'active' })

    with_allowed_gate(org: 'acme') { get '/auth/github/callback' }

    assert_redirected_to root_url
    follow_redirect!

    assert_response :success
  end

  test 'callback for a non-member creates no session and redirects to sign in' do
    fake_http.stub_get('https://api.github.com/user/memberships/orgs/acme', status: 404, body: { message: 'Not Found' })

    with_allowed_gate(org: 'acme') { get '/auth/github/callback' }

    assert_redirected_to new_session_path
    assert_signed_out
  end

  test 'callback when GitHub answers 502 creates no session and says GitHub could not be reached' do
    fake_http.stub_get('https://api.github.com/user/memberships/orgs/acme', status: 502, body: 'Bad Gateway')

    with_allowed_gate(org: 'acme') { get '/auth/github/callback' }

    assert_redirected_to new_session_path
    assert_equal "Couldn't reach GitHub to check your membership. Try again.", flash[:alert]
    assert_signed_out
  end

  test 'callback when the GitHub request fails creates no session and says GitHub could not be reached' do
    fake_http.stub_error('https://api.github.com/user/memberships/orgs/acme',
                         Providers::Http::Error.new('Net::OpenTimeout: execution expired'))

    with_allowed_gate(org: 'acme') { get '/auth/github/callback' }

    assert_redirected_to new_session_path
    assert_equal "Couldn't reach GitHub to check your membership. Try again.", flash[:alert]
    assert_signed_out
  end

  test 'callback for an active team member creates a session and redirects to root' do
    fake_http.stub_get('https://api.github.com/orgs/acme/teams/core/memberships/alice', body: { state: 'active' })

    with_allowed_gate(team: 'acme/core') { get '/auth/github/callback' }

    assert_redirected_to root_url
    follow_redirect!

    assert_response :success
  end

  test 'callback for a pending team member creates no session' do
    fake_http.stub_get('https://api.github.com/orgs/acme/teams/core/memberships/alice', body: { state: 'pending' })

    with_allowed_gate(team: 'acme/core') { get '/auth/github/callback' }

    assert_redirected_to new_session_path
    assert_equal "Your GitHub account isn't in acme/core.", flash[:alert]
    assert_signed_out
  end

  test 'callback with both org and team configured checks the team' do
    fake_http.stub_get('https://api.github.com/user/memberships/orgs/acme', body: { state: 'active' })
    fake_http.stub_get('https://api.github.com/orgs/acme/teams/core/memberships/alice',
                       status: 404, body: { message: 'Not Found' })

    with_allowed_gate(org: 'acme', team: 'acme/core') { get '/auth/github/callback' }

    assert_redirected_to new_session_path
    assert_equal "Your GitHub account isn't in acme/core.", flash[:alert]
    assert_signed_out
  end

  test 'callback with no allowed org or team configured is denied' do
    with_allowed_gate(org: nil, team: nil) { get '/auth/github/callback' }

    assert_redirected_to new_session_path
    assert_signed_out
  end

  test 'a signed-out visitor to Delivery is sent to the home page' do
    get delivery_path

    assert_redirected_to root_path
    follow_redirect!

    assert_select 'section[aria-labelledby="home-title"] p.notice[role="status"]', 'Sign in to open that page.'
    assert_select '.notice', count: 1
  end

  test 'a session older than two weeks is signed out' do
    sign_in_as users(:alice)

    travel 2.weeks + 1.minute

    assert_signed_out
  end

  test 'signing out lands on the home page, signed out' do
    sign_in_as users(:alice)

    delete session_path

    assert_redirected_to root_path
    follow_redirect!

    assert_select 'form[action="/auth/github"] button', 'Sign in with GitHub'
  end

  test 'signing in as ADMIN_GITHUB_LOGIN on a new install opens Settings' do
    fake_http.stub_get('https://api.github.com/user/memberships/orgs/acme', body: { state: 'active' })

    with_first_admin('alice') { with_allowed_gate(org: 'acme') { get '/auth/github/callback' } }
    get settings_provider_connections_path

    assert_response :success
  end

  private

  def with_first_admin(login)
    previous = ENV.fetch('ADMIN_GITHUB_LOGIN', nil)
    ENV['ADMIN_GITHUB_LOGIN'] = login
    yield
  ensure
    ENV['ADMIN_GITHUB_LOGIN'] = previous
  end

  def with_allowed_gate(org: nil, team: nil)
    previous = ENV.slice('ALLOWED_GITHUB_ORG', 'ALLOWED_GITHUB_TEAM')
    ENV.update('ALLOWED_GITHUB_ORG' => org, 'ALLOWED_GITHUB_TEAM' => team)
    yield
  ensure
    ENV.update('ALLOWED_GITHUB_ORG' => previous['ALLOWED_GITHUB_ORG'],
               'ALLOWED_GITHUB_TEAM' => previous['ALLOWED_GITHUB_TEAM'])
  end

  def assert_signed_out
    get delivery_path

    assert_redirected_to root_path
  end
end
