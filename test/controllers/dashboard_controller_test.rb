# frozen_string_literal: true

require 'test_helper'

class DashboardControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test class for the Delivery page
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

  test 'an event in the range is drawn on the beat strip, passed to the charts, named under each chart ' \
       'and listed in the table views, and one outside the range is not' do # rubocop:disable Minitest/MultipleAssertions -- one event, five places it shows
    connect('github')
    connect('heroku')
    (1..5).each { ship(it, lead_time_hours: 5) }
    Annotation.create!(occurred_on: Date.new(2026, 12, 3), label: 'Feature freeze')
    Annotation.create!(occurred_on: Date.new(2025, 12, 3), label: 'Pricing launch')
    marker = '"annotation":{"annotations":{"event0":{"type":"line","scaleID":"x","value":23}}}'

    get root_path(range: '30d')

    assert_select '#beat-strip-title ~ svg title', text: 'Dec 3, Feature freeze'
    assert_equal 2, response.body.scan(marker).size
    assert_select 'p', text: 'Events: Dec 3 Feature freeze', count: 3
    assert_select 'table caption', text: 'Events in this range', count: 2
    assert_no_match 'Pricing launch', response.body
  end

  test 'with no event in the range the Delivery page shows no events line' do
    connect('github')
    connect('heroku')
    (1..5).each { ship(it, lead_time_hours: 5) }
    Annotation.create!(occurred_on: Date.new(2025, 12, 3), label: 'Pricing launch')

    get root_path(range: '30d')

    assert_select '#tile-deploys .figure', '5'
    assert_select 'p', text: /\AEvents:/, count: 0
  end

  test 'in a range longer than a year each day is named with its year and the lead time chart reads names ' \
       'as labels, not dates, so the same day a year apart keeps its own bucket' do
    connect('github')
    connect('heroku')
    (1..5).each { ship(it, lead_time_hours: 5) }

    get root_path(range: 'custom', start_date: '2025-11-01', end_date: '2026-12-09', granularity: 'day')

    assert_match '["Dec 3, 2025",0]', response.body
    assert_match '["Dec 3, 2026",1]', response.body
    assert_match(/new Chartkick\["AreaChart"\]\([^;]*"discrete":true/, response.body)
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
