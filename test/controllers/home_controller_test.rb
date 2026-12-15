# frozen_string_literal: true

require 'test_helper'

class HomeControllerTest < ActionDispatch::IntegrationTest
  # Any table but the two a sign-in check reads: a team table added later is covered by default.
  TEAM_DATA = /FROM "(?!sessions"|users")\w+"/

  test 'a signed-out visitor sees the home page' do # rubocop:disable Minitest/MultipleAssertions -- the headline, the one action, the logo and no nav
    get root_path

    assert_response :success
    assert_select 'h1', "See how your team's delivery is going"
    assert_select 'form[action="/auth/github"] button', 'Sign in with GitHub'
    assert_select 'img[src*="logo"]'
    assert_select 'nav[aria-label="Main"]', count: 0
  end

  test 'a signed-in user sees links to every page, with the range' do # rubocop:disable Minitest/MultipleAssertions -- one link per page, no People, and the brand link
    sign_in_as users(:alice)

    get root_path(range: '90d')

    assert_select 'h1', 'Home'
    assert_select 'main a[href=?]', '/delivery?range=90d', 'Delivery'
    assert_select 'main a[href=?]', '/flow?range=90d', 'Flow'
    assert_select 'main a[href=?]', '/code_health?range=90d', 'Code health'
    assert_select 'main a[href=?]', '/deploys?range=90d', 'Deploys'
    assert_select 'main a[href=?]', '/in_progress?range=90d', 'In progress'
    assert_select 'main a[href^="/people"]', count: 0
    assert_select 'nav a[href="/"][aria-current="page"] img[src*="logo"]'
  end

  test "a steward's home page links to People" do
    sign_in_as_steward

    get root_path

    assert_select 'main a[href=?]', '/people?range=30d', 'People'
  end

  test 'a visitor who opens the home page directly sees no sign-in notice' do
    get root_path

    assert_select '.notice', count: 0
  end

  test 'signing in from the home page returns to the page first asked for' do
    get deployments_path

    assert_redirected_to root_path

    with_github_sign_in_for_alice { get '/auth/github/callback' }

    assert_redirected_to deployments_url
  end

  test 'the signed-in home page loads the readings in a frame and queries no team data' do # rubocop:disable Minitest/MultipleAssertions -- no query, the frame with the range, no tiles and no samples
    add_team_data
    sign_in_as users(:alice)

    assert_no_queries_match(TEAM_DATA) { get root_path(range: '90d') }

    assert_select 'turbo-frame#home_readings[src=?][target="_top"]', '/home/readings?range=90d'
    assert_select '[id^="tile-"]', count: 0
    assert_select 'svg[aria-label^="Sample"]', count: 0
  end

  test 'a signed-out visitor gets no team numbers' do # rubocop:disable Minitest/MultipleAssertions -- no query, the page, no frame and no tiles
    add_team_data

    assert_no_queries_match(TEAM_DATA) { get root_path }

    assert_response :success
    assert_select 'turbo-frame', count: 0
    assert_select '[id^="tile-"]', count: 0
  end

  test 'the public home page shows a sample beat strip that says it is a sample' do # rubocop:disable Minitest/MultipleAssertions -- its accessible name, the sample sentence, and the Deploy key's tone
    get root_path

    assert_select 'svg[role="img"][aria-label=?]',
                  'Sample beat strip: 53 production deploys in 90 days, 2 failed, 1 rollback, 1 incident'
    assert_select 'p', /drawn from sample data/
    assert_select 'section[aria-labelledby="home-strip"] ul li:first-child svg.text-ink'
    assert_select 'section[aria-labelledby="home-strip"] ul li:first-child svg.text-ink-muted', count: 0
  end

  test 'the public home page shows a sample for each page and says they are samples' do # rubocop:disable Minitest/MultipleAssertions -- one row per page, two drawn samples, the sample sentence and no links
    get root_path

    assert_select 'h3', 5
    assert_select 'svg[role="img"][aria-label^="Sample stage medians"]'
    assert_select 'svg[role="img"][aria-label^="Sample merged PRs"]'
    assert_select 'p', /The examples here are drawn from sample data/
    assert_select 'main a', count: 0
  end

  private

  def add_team_data
    %w[github heroku].each { ProviderConnection.create!(provider: it, enabled: true, last_synced_at: 5.minutes.ago) }
    (1..5).each do |day|
      Deployment.create!(external_id: "rel-#{day}", deployed_at: Time.utc(2026, 12, day, 12), status: 'succeeded')
    end
  end

  def with_github_sign_in_for_alice(&)
    mock_github_auth_for_alice
    fake_http.stub_get('https://api.github.com/user/memberships/orgs/acme', body: { state: 'active' })
    with_allowed_org('acme', &)
  ensure
    OmniAuth.config.mock_auth.delete(:github)
    OmniAuth.config.test_mode = false
  end

  def mock_github_auth_for_alice
    OmniAuth.config.test_mode = true
    OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
      provider: 'github', uid: '1001',
      info: { nickname: 'alice', name: 'Alice', image: 'https://avatars.githubusercontent.com/u/1001' },
      credentials: { token: 'gho_alice' }
    )
  end

  def with_allowed_org(org)
    previous = ENV.slice('ALLOWED_GITHUB_ORG', 'ALLOWED_GITHUB_TEAM')
    ENV.update('ALLOWED_GITHUB_ORG' => org, 'ALLOWED_GITHUB_TEAM' => nil)
    yield
  ensure
    ENV.update('ALLOWED_GITHUB_ORG' => previous['ALLOWED_GITHUB_ORG'],
               'ALLOWED_GITHUB_TEAM' => previous['ALLOWED_GITHUB_TEAM'])
  end
end
