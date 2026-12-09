# frozen_string_literal: true

require 'test_helper'

class DashboardControllerTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:alice))
  end

  test 'the Delivery page shows the deploy count and median lead time for the selected range ' \
       'with links to their evidence' do # rubocop:disable Minitest/MultipleAssertions -- two tiles, each with its value and its link
    connect('github')
    connect('heroku')
    [10, 20, 30, 40, 50].each_with_index { |hours, index| ship(index + 1, lead_time_hours: hours) }

    get root_path(range: '30d')

    assert_select '#tile-deploys .figure', '5'
    assert_select '#tile-lead-time .figure', '30 h'
    assert_select '#tile-deploys a[href=?]', '/deploys?range=30d', text: 'See 5 deploys'
    assert_select '#tile-lead-time a[href=?]', '/pull_requests?deployed=true&range=30d&sort=lead_time',
                  text: 'See 5 PRs'
  end

  test 'the lead time note on merged PRs not deployed yet links to them with the same range and attribution' do
    connect('github')
    connect('heroku')
    ship(1, lead_time_hours: 5, attribution: :human)
    PullRequest.create!(external_id: 'pr-2', number: 2, opened_at: Time.utc(2026, 12, 1),
                        merged_at: Time.utc(2026, 12, 2), attribution: :human)

    get root_path(range: '90d', attribution: 'human')

    assert_select '#tile-lead-time a[href=?]', '/pull_requests?attribution=human&deployed=false&range=90d',
                  text: '1 merged PR not deployed yet, not counted'
  end

  test 'an invalid date range falls back to the last 30 days' do
    connect('github')
    connect('heroku')
    ship(1, lead_time_hours: 5)

    get root_path(range: 'custom', start_date: '2026-02-31', end_date: 'yesterday')

    assert_response :success
    assert_select 'input[type=radio][value="30d"][checked]'
    assert_match 'Nov 10 – Dec 9, compared with Oct 11 – Nov 9.', response.body
  end

  test 'the filter bar is rendered inside the dashboard frame' do
    connect('github')
    connect('heroku')
    ship(1, lead_time_hours: 5)

    get root_path

    assert_select 'turbo-frame#dashboard form input[type=radio]', 5
  end

  test 'a filter change inside the dashboard frame carries the new filters to the nav links' do
    connect('github')
    connect('heroku')
    ship(1, lead_time_hours: 5)

    get root_path(range: '90d'), headers: { 'Turbo-Frame' => 'dashboard' }

    assert_select 'turbo-frame#dashboard turbo-stream[action=update][targets=?] a[href=?]', '[data-nav-pages]',
                  '/flow?range=90d', text: 'Flow'
  end

  test 'a tile for a provider that is not connected shows a connect prompt and no number' do
    connect('github')
    connect('heroku', enabled: false)
    ship(1, lead_time_hours: 5)

    get root_path

    assert_select '#tile-deploys', text: /Connect Heroku to measure deploys\./
    assert_select '#tile-deploys .figure', 0
  end

  test 'with nothing connected the page shows the setup checklist' do
    get root_path

    assert_select 'h2', 'Set up Oarbeat'
    assert_select 'turbo-frame#dashboard', 0
  end

  private

  def connect(provider, enabled: true)
    ProviderConnection.create!(provider:, enabled:, last_synced_at: 5.minutes.ago)
  end

  def ship(number, lead_time_hours:, **attributes)
    deployed_at = Time.utc(2026, 12, 1 + number, 12)
    deployment = Deployment.create!(external_id: "rel-#{number}", deployed_at:, status: 'succeeded')
    Commit.create!(sha: "merge-#{number}", deployment:)
    PullRequest.create!(external_id: "pr-#{number}", number:, opened_at: deployed_at - lead_time_hours.hours,
                        merged_at: deployed_at - 1.minute, merge_commit_sha: "merge-#{number}", **attributes)
  end
end
