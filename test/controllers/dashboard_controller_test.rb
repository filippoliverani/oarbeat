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

    get delivery_path(range: '30d')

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

    get delivery_path(range: '90d', attribution: 'human')

    assert_select '#tile-lead-time a[href=?]', '/pull_requests?attribution=human&deployed=false&range=90d',
                  text: '1 merged PR not deployed yet, not counted'
  end

  test 'an invalid date range falls back to the last 30 days' do
    connect('github')
    connect('heroku')
    ship(1, lead_time_hours: 5)

    get delivery_path(range: 'custom', start_date: '2026-02-31', end_date: 'yesterday')

    assert_response :success
    assert_select 'input[type=radio][value="30d"][checked]'
    assert_match 'Nov 10 – Dec 9, compared with Oct 11 – Nov 9.', response.body
  end

  test 'the filter bar is rendered inside the dashboard frame' do
    connect('github')
    connect('heroku')
    ship(1, lead_time_hours: 5)

    get delivery_path

    assert_select 'turbo-frame#dashboard form input[type=radio]', 5
    assert_select 'select[name=repository]', 0
  end

  test 'the filter bar offers a repository once two are tracked' do
    connect('github').update!(settings: { 'repo' => 'acme/shop, acme/api' })
    connect('heroku')
    ship(1, lead_time_hours: 5)

    get delivery_path

    assert_equal(['All repositories', 'acme/shop', 'acme/api'],
                 css_select('select[name=repository] option').map(&:text))
  end

  test 'a filter change inside the dashboard frame carries the new filters to the nav links' do
    connect('github')
    connect('heroku')
    ship(1, lead_time_hours: 5)

    get delivery_path(range: '90d'), headers: { 'Turbo-Frame' => 'dashboard' }

    assert_select 'turbo-frame#dashboard turbo-stream[action=update][targets=?] a[href=?]', '[data-nav-pages]',
                  '/flow?range=90d', text: 'Flow'
  end

  test 'a tile for a provider that is not connected shows a connect prompt and no number' do
    connect('github')
    connect('heroku', enabled: false)
    ship(1, lead_time_hours: 5)

    get delivery_path

    assert_select '#tile-deploys', text: /Connect a deploy source to measure deploys\./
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

    get delivery_path(range: '30d')

    assert_select '#beat-strip-title ~ svg title', text: 'Dec 3, Feature freeze'
    assert_equal 3, response.body.scan(marker).size
    assert_select 'p', text: 'Events: Dec 3 Feature freeze', count: 4
    assert_select 'table caption', text: 'Events in this range', count: 3
    assert_no_match 'Pricing launch', response.body
  end

  test 'with no event in the range the Delivery page shows no events line' do
    connect('github')
    connect('heroku')
    (1..5).each { ship(it, lead_time_hours: 5) }
    Annotation.create!(occurred_on: Date.new(2025, 12, 3), label: 'Pricing launch')

    get delivery_path(range: '30d')

    assert_select '#tile-deploys .figure', '5'
    assert_select 'p', text: /\AEvents:/, count: 0
  end

  test 'in a range longer than a year each day is named with its year and the lead time chart reads names ' \
       'as labels, not dates, so the same day a year apart keeps its own bucket' do
    connect('github')
    connect('heroku')
    (1..5).each { ship(it, lead_time_hours: 5) }

    get delivery_path(range: 'custom', start_date: '2025-11-01', end_date: '2026-12-09', granularity: 'day')

    assert_match '["Dec 3, 2025",0]', response.body
    assert_match '["Dec 3, 2026",1]', response.body
    assert_match(/new Chartkick\["AreaChart"\]\([^;]*"discrete":true/, response.body)
  end

  test 'the Delivery page shows the failure count next to the failure rate and links to the failed deploys' do
    connect('github')
    connect('heroku')
    (1..5).each { ship(it, lead_time_hours: 5) }
    Deployment.create!(external_id: 'rel-rollback', deployed_at: Time.utc(2026, 12, 4, 13), status: 'succeeded',
                       is_rollback: true)

    get delivery_path(range: '30d')

    # 6 deploys, the one on Dec 4 at 12:00 rolled back: 1 / 6 = 17%
    assert_select '#tile-change-failure-rate .figure', '17%'
    assert_select '#tile-change-failure-rate p', text: '1 of 6 deploys'
    assert_select '#tile-change-failure-rate a[href=?]', '/deploys?failed=true&range=30d', text: 'See 1 failure'
  end

  test 'the beat strip names the failed mark only when a deploy in the range failed' do
    connect('github')
    connect('heroku')
    (1..5).each { ship(it, lead_time_hours: 5) }

    get delivery_path(range: '30d')

    assert_select '#beat-strip-title ~ p span', 0

    Deployment.create!(external_id: 'rel-rollback', deployed_at: Time.utc(2026, 12, 4, 13), status: 'succeeded',
                       is_rollback: true)
    get delivery_path(range: '30d')

    assert_equal(%w[Failed Rollback], css_select('#beat-strip-title ~ p span').map { it.text.strip })
  end

  test 'with fewer than five deploys the Delivery page still shows the failure count next to the failure rate' do
    connect('github')
    connect('heroku')
    (1..2).each { ship(it, lead_time_hours: 5) }
    Deployment.create!(external_id: 'rel-rollback', deployed_at: Time.utc(2026, 12, 4, 13), status: 'succeeded',
                       is_rollback: true)

    get delivery_path(range: '30d')

    # 3 deploys, the one on Dec 2 at 12:00 rolled back: 1 / 3 = 33%
    assert_select '#tile-change-failure-rate .figure', '33%'
    assert_select '#tile-change-failure-rate p', text: '1 of 3 deploys'
  end

  test 'with Datadog disabled the change failure rate says it counts rollbacks only' do
    connect('heroku')
    connect('datadog', enabled: false)
    (1..5).each { ship(it, lead_time_hours: 5) }

    get delivery_path(range: '30d')

    assert_select '#tile-change-failure-rate p', text: 'Counting rollbacks only. Connect Datadog to count incidents.'
  end

  test 'with Datadog disabled the change failure rate drops the rollbacks-only note when incidents linked ' \
       'before still count as failures' do
    connect('heroku')
    connect('datadog', enabled: false)
    (1..5).each { ship(it, lead_time_hours: 5) }
    Incident.create!(external_id: 'mon-1:a', triggered_at: Time.utc(2026, 12, 3, 13),
                     deployment: Deployment.find_by!(external_id: 'rel-2'))

    get delivery_path(range: '30d')

    # 5 deploys, the one on Dec 3 at 12:00 linked to the incident: 1 / 5 = 20%
    assert_select '#tile-change-failure-rate .figure', '20%'
    assert_select '#tile-change-failure-rate p', text: /Counting rollbacks only/, count: 0
  end

  test 'with no resolved incident in the range the time to restore still names the incidents still open' do
    connect('heroku')
    connect('datadog')
    ship(1, lead_time_hours: 5)
    Incident.create!(external_id: 'mon-1:a', triggered_at: Time.utc(2026, 12, 3, 13))

    get delivery_path(range: '30d')

    assert_select '#tile-time-to-restore p', text: /No resolved incidents/
    assert_select '#tile-time-to-restore p', text: '1 incident still open, not counted'
  end

  test 'the Delivery page shows the rework count next to the rework rate, states the rule ' \
       'and links to the rework deploys' do # rubocop:disable Minitest/MultipleAssertions -- the rate, its count, the rule and its link
    connect('github')
    connect('heroku')
    connect('datadog')
    (1..5).each { ship(it, lead_time_hours: 5) }
    Incident.create!(external_id: 'mon-1:a', triggered_at: Time.utc(2026, 12, 3), resolved_at: Time.utc(2026, 12, 4))

    get delivery_path(range: '30d')

    # 5 deploys, the one on Dec 3 at 12:00 made during the incident: 1 / 5 = 20%
    assert_select '#tile-rework-rate .figure', '20%'
    assert_select '#tile-rework-rate p', text: '1 of 5 deploys'
    assert_select '#tile-rework-rate p', text: 'Inferred: deploys made while an incident was open'
    assert_select '#tile-rework-rate a[href=?]', '/deploys?range=30d&rework=true', text: 'See 1 deploy'
  end

  test 'the Deploys tile lists PR size, merge frequency and deploy time ' \
       'with links to the tiles that own them' do # rubocop:disable Minitest/MultipleAssertions -- three indicators, each with its link and value
    connect('github')
    connect('heroku')
    (2..6).each do |number|
      ship(number, lead_time_hours: 5, merge_to_deploy: 2.hours, author: 'alice', additions: 80, deletions: 20)
    end

    get delivery_path(range: '7d')

    assert_select '#tile-deploys h3', 'What moves this'
    assert_select '#tile-deploys dt a[href=?]', '/code_health?range=7d#tile-pr-size', text: 'PR size'
    assert_select '#tile-deploys dd', text: '100 lines'
    assert_select '#tile-deploys dd', text: '5 merged PRs'
    assert_select '#tile-deploys dt a[href=?]', '/flow?range=7d#tile-merge-frequency', text: 'Merge frequency'
    assert_select '#tile-deploys dd', text: '5.0 a week per contributor'
    assert_select '#tile-deploys dt a[href=?]', '/flow?range=7d#cycle-time', text: 'Deploy time'
    assert_select '#tile-deploys dd', text: '2 h'
  end

  test 'a tile with deploys and no merged PRs shows no What moves this list' do
    connect('github')
    connect('heroku')
    (1..5).each do |day|
      Deployment.create!(external_id: "rel-#{day}", deployed_at: Time.utc(2026, 12, day, 12), status: 'succeeded')
    end

    get delivery_path(range: '30d')

    assert_select '#tile-deploys .figure', '5'
    assert_select '#tile-deploys h3', 0
  end

  test 'an indicator from fewer than 5 PRs reads Based on N PRs' do
    connect('github')
    connect('heroku')
    (1..3).each { ship(it, lead_time_hours: 5) }

    get delivery_path(range: '30d')

    assert_select '#tile-deploys dd', text: 'Based on 3 merged PRs'
  end

  test 'Lead time, Change failure rate and Time to restore each list their own indicators' do # rubocop:disable Minitest/MultipleAssertions -- three tiles with their own lists, and one with none
    connect('github')
    connect('heroku')
    connect('datadog')
    (1..5).each { ship(it, lead_time_hours: 5, first_reviewed_at: Time.utc(2026, 12, 1 + it, 8)) }
    past_window = PullRequest.create!(external_id: 'pr-6', number: 6, opened_at: Time.utc(2026, 11, 14),
                                      merged_at: Time.utc(2026, 11, 15), additions: 10, deletions: 0)
    past_window.pull_request_files.create!(path: 'app/models/order.rb', additions: 10, deletions: 0)
    Incident.create!(external_id: 'mon-1:a', triggered_at: Time.utc(2026, 12, 3, 13),
                     resolved_at: Time.utc(2026, 12, 3, 14))

    get delivery_path(range: '30d')

    assert_equal ['Pickup time', 'Review time', 'Deploy time'], indicator_labels('lead-time')
    assert_equal ['PR size', '14-day churn'], indicator_labels('change-failure-rate')
    assert_equal ['Deploy time', 'Lead time'], indicator_labels('time-to-restore')
    assert_select '#tile-rework-rate h3', 0
  end

  test 'each DORA tile shows its level from the published limits, ' \
       'and Rework rate shows none' do # rubocop:disable Minitest/MultipleAssertions -- four tiles with a level, one without
    connect('github')
    connect('heroku')
    connect('datadog')
    (1..5).each { ship(it, lead_time_hours: 30) }
    failed = Deployment.find_by!(external_id: 'rel-2')
    (1..5).each do |day|
      Incident.create!(external_id: "mon-1:#{day}", triggered_at: Time.utc(2026, 12, day, 14),
                       resolved_at: Time.utc(2026, 12, day, 14, 30), deployment: failed)
    end

    get delivery_path(range: '30d')

    # 30 days over 5 deploys is one every 6 days; 1 of 5 deploys failed is 20%
    assert_select '#tile-deploys p', text: 'DORA level High'
    assert_select '#tile-lead-time p', text: 'DORA level High'
    assert_select '#tile-change-failure-rate p', text: 'DORA level Low'
    assert_select '#tile-time-to-restore p', text: 'DORA level Elite'
    assert_select '#tile-rework-rate', text: /DORA level/, count: 0
  end

  test 'a tile based on fewer than 5 deploys shows no DORA level' do
    connect('github')
    connect('heroku')
    (1..3).each { ship(it, lead_time_hours: 30) }

    get delivery_path(range: '30d')

    assert_select '#tile-deploys .figure', '3'
    assert_select '#tile-deploys', text: /DORA level/, count: 0
  end

  test 'with nothing connected the page shows the setup checklist' do
    get delivery_path

    assert_select 'h2', 'Set up Oarbeat'
    assert_select 'turbo-frame#dashboard', 0
  end

  test 'the setup list marks the deploy source done when only the deploy webhook is enabled' do
    connect('deploys')

    get delivery_path

    assert_select 'section[aria-labelledby="setup-title"] li', text: /Connect a deploy source\s+Done/
    assert_select 'section[aria-labelledby="setup-title"] li', text: /Connect GitHub\s+Not done/
  end

  test 'the first-run steps link to the connection forms for an admin only' do
    get delivery_path

    assert_select 'section[aria-labelledby="setup-title"] a', count: 0

    sign_in_as_admin
    get delivery_path

    assert_select 'section[aria-labelledby="setup-title"] a', count: 2
  end

  test 'on a first run, a member is told an admin sets up Oarbeat in Settings' do
    get delivery_path

    assert_select 'section[aria-labelledby="setup-title"] p', text: /An admin sets them up in Settings\./

    sign_in_as_admin
    get delivery_path

    assert_select 'section[aria-labelledby="setup-title"] p', text: /An admin/, count: 0
  end

  test 'a member sees a failed sync and no deploy source ' \
       'with no link to Settings' do # rubocop:disable Minitest/MultipleAssertions -- both states for a member, then both links for an admin
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago,
                               last_sync_error: 'Bad credentials', last_sync_error_at: 1.hour.ago)
    PullRequest.create!(external_id: 'pr-1', number: 1, opened_at: Time.utc(2026, 12, 1))
    get delivery_path

    assert_select '#beat-strip-title ~ p', text: /Connect a deploy source to see each deploy\./
    assert_select 'span', text: /GitHub sync failed at \d\d:\d\d:\s+Bad credentials\./
    assert_select 'a[href^="/settings"]', count: 0

    sign_in_as_admin
    get delivery_path

    assert_select 'a[href=?]', edit_settings_provider_connection_path('github'), text: 'Fix in Settings'
    assert_select '#beat-strip-title ~ p a', text: 'Open Settings'
  end

  test 'the nav links to Settings for an admin only' do
    sign_in_as users(:bob)
    get delivery_path

    assert_select 'nav a[href=?]', settings_provider_connections_path, count: 0

    sign_in_as_admin users(:bob)
    get delivery_path

    assert_select 'nav a[href=?]', settings_provider_connections_path
  end

  private

  def indicator_labels(tile)
    css_select("#tile-#{tile} dt a").map { it.text.strip }
  end

  def connect(provider, enabled: true)
    ProviderConnection.create!(provider:, enabled:, last_synced_at: 5.minutes.ago)
  end

  def ship(number, lead_time_hours:, merge_to_deploy: 1.minute, **attributes)
    deployed_at = Time.utc(2026, 12, 1 + number, 12)
    deployment = Deployment.create!(external_id: "rel-#{number}", deployed_at:, status: 'succeeded')
    Commit.create!(sha: "merge-#{number}", deployment:)
    PullRequest.create!(external_id: "pr-#{number}", number:, opened_at: deployed_at - lead_time_hours.hours,
                        merged_at: deployed_at - merge_to_deploy, merge_commit_sha: "merge-#{number}", **attributes)
  end
end
