# frozen_string_literal: true

require 'test_helper'

class DeploymentsControllerTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:alice))
  end

  test 'the deploys list shows the production deploys in the range, newest first, with their pull request counts' do
    deploy(1, at: Time.utc(2026, 12, 2, 10))
    newest = deploy(2, at: Time.utc(2026, 12, 5, 10))
    deploy(3, at: Time.utc(2026, 12, 6, 10), status: 'failed')
    deploy(4, at: Time.utc(2026, 12, 6, 11), environment: 'staging')
    deploy(5, at: Time.utc(2026, 10, 1, 10))
    ship(10, deployment: newest)
    ship(11, deployment: newest)

    get deployments_path(range: '30d')

    rows = css_select('#deploys tbody tr:has(td)')

    assert_equal([%w[v2 2], %w[v1 0]], rows.map { |row| row.css('td').map { it.text.strip }.values_at(0, 3) })
  end

  test 'the deploys list names the service once deploys come from more than one' do
    deploy(1, at: Time.utc(2026, 12, 2, 10), service: 'api')
    get deployments_path(range: '30d')

    assert_select '#deploys', text: /api/, count: 0

    deploy(2, at: Time.utc(2026, 12, 5, 10), service: 'web')
    get deployments_path(range: '30d')

    assert_equal(%w[web api], css_select('#deploys [data-role="deploy-service"]').map { it.text.strip })
  end

  test 'the list shows only the deploys of the filtered repository' do
    ProviderConnection.create!(provider: 'github', settings: { 'repo' => 'acme/shop, acme/api' })
    deploy(1, at: Time.utc(2026, 12, 2, 10), repository: 'acme/api')
    deploy(2, at: Time.utc(2026, 12, 5, 10), repository: 'acme/shop')

    get deployments_path(range: '30d', repository: 'acme/api')

    assert_equal(%w[v1], css_select('#deploys tbody tr:has(td) td:first-child a').map(&:text))
  end

  test 'the deploys list filtered to failed shows only failed deploys' do
    rolled_back = deploy(1, at: Time.utc(2026, 12, 2, 10))
    deploy(2, at: Time.utc(2026, 12, 2, 11), is_rollback: true)
    with_incident = deploy(3, at: Time.utc(2026, 12, 4, 10))
    deploy(4, at: Time.utc(2026, 12, 5, 10))
    Incident.create!(external_id: 'mon-1:a', triggered_at: Time.utc(2026, 12, 4, 10, 20), deployment: with_incident)

    get deployments_path(range: '30d', failed: true)

    assert_equal([["v#{with_incident.version}", 'Failed'], ["v#{rolled_back.version}", 'Failed']],
                 css_select('#deploys tbody tr:has(td)').map { |row| deploy_row(row) })
  end

  test 'the deploys list filtered to rework shows only deploys made during an incident' do
    deploy(1, at: Time.utc(2026, 12, 2, 10))
    during = deploy(2, at: Time.utc(2026, 12, 3, 12))
    deploy(3, at: Time.utc(2026, 12, 4, 12))
    Incident.create!(external_id: 'mon-1:a', triggered_at: Time.utc(2026, 12, 3, 11),
                     resolved_at: Time.utc(2026, 12, 4, 12))

    get deployments_path(range: '30d', rework: true)

    assert_equal([["v#{during.version}", 'During incident']],
                 css_select('#deploys tbody tr:has(td)').map { |row| deploy_row(row) })
  end

  test 'a deploy page lists the pull requests it shipped with each lead time and links to the deploy ' \
       'that rolled it back' do
    shipped = deploy(41, at: Time.utc(2026, 12, 2, 12))
    rollback = deploy(42, at: Time.utc(2026, 12, 3, 9), is_rollback: true)
    ship(7, deployment: shipped, first_commit_at: Time.utc(2026, 12, 1, 6))
    ship(8, deployment: shipped, first_commit_at: Time.utc(2026, 12, 2, 7))

    get deployment_path(shipped)

    # 2026-12-01 06:00 to 2026-12-02 12:00 is 30 h; 07:00 to 12:00 is 5 h
    assert_equal [['#7', '30 h'], ['#8', '5 h']], shipped_rows
    assert_select 'a[href=?]', deployment_path(rollback), text: 'v42'
  end

  test 'a failed deploy page says the deploy failed' do
    rolled_back = deploy(41, at: Time.utc(2026, 12, 2, 12))
    deploy(42, at: Time.utc(2026, 12, 3, 9), is_rollback: true)
    with_incident = deploy(43, at: Time.utc(2026, 12, 4, 10))
    Incident.create!(external_id: 'mon-1:a', triggered_at: Time.utc(2026, 12, 4, 10, 20), deployment: with_incident)
    healthy = deploy(44, at: Time.utc(2026, 12, 5, 10))

    statuses = [rolled_back, with_incident, healthy].map do |deployment|
      get deployment_path(deployment)
      css_select('[data-role="deploy-status"]').text.strip
    end

    assert_equal %w[Failed Failed Succeeded], statuses
  end

  test 'for a member only their own name links to a person on a deploy page' do
    shipped = deploy(41, at: Time.utc(2026, 12, 2, 12))
    ship(7, deployment: shipped, author: 'alice')
    ship(8, deployment: shipped, author: 'bob')

    get deployment_path(shipped)

    assert_select '#shipped a[href^="/people/alice"]'
    assert_select '#shipped a[href^="/people/bob"]', count: 0
    assert_select '#shipped td[data-label="Author"]', text: 'bob'
  end

  private

  def shipped_rows
    css_select('#shipped tbody tr').map { |row| [row.at_css('td a').text[/#\d+/], row.css('td').last.text.strip] }
  end

  def deploy(version, at:, **)
    Deployment.create!(external_id: "rel-#{version}", version:, deployed_at: at, status: 'succeeded',
                       commit_sha: "sha#{version}abcdef", **)
  end

  def ship(number, deployment:, first_commit_at: Time.utc(2026, 12, 1), author: 'erin')
    Commit.create!(sha: "merge-#{number}", deployment:)
    PullRequest.create!(external_id: "pr-#{number}", number:, title: "PR #{number}", author:,
                        opened_at: first_commit_at, first_commit_at:, merged_at: first_commit_at + 1.hour,
                        merge_commit_sha: "merge-#{number}")
  end

  def deploy_row(row)
    [row.at_css('td a').text, row.at_css('[data-role="deploy-flags"]')&.text]
  end
end
