# frozen_string_literal: true

require 'test_helper'

class PullRequestsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test class for the list's filters and sorts
  setup do
    travel_to Time.utc(2026, 12, 9, 12)
  end

  test 'the pull request list filtered to over a size shows only larger pull requests, largest first' do
    sign_in_as(users(:alice))
    merged(1, loc: 100)
    merged(2, loc: 300)
    merged(3, loc: 900)

    get pull_requests_path(range: '30d', over_loc: 200, sort: 'loc')

    assert_equal ['#3', '#2'], listed_numbers
  end

  test 'the pull request list filtered to deployed and sorted by lead time lists the slowest first' do
    sign_in_as(users(:alice))
    deployment = Deployment.create!(external_id: 'rel-1', deployed_at: Time.utc(2026, 12, 5, 12), status: 'succeeded')
    shipped(1, deployment:, lead_time_hours: 5)
    shipped(2, deployment:, lead_time_hours: 30)
    shipped(3, deployment:, lead_time_hours: 12)
    merged(4, loc: 10)

    get pull_requests_path(range: '30d', deployed: true, sort: 'lead_time')

    assert_equal ['#2', '#3', '#1'], listed_numbers
  end

  test 'the pull request list filtered to not deployed shows merged pull requests with no deploy in the range' do
    sign_in_as(users(:alice))
    deployment = Deployment.create!(external_id: 'rel-1', deployed_at: Time.utc(2026, 12, 5, 12), status: 'succeeded')
    shipped(1, deployment:, lead_time_hours: 5)
    merged(2, loc: 10, merged_at: Time.utc(2026, 12, 1))
    PullRequest.create!(external_id: 'pr-3', number: 3, title: 'PR 3', state: 'open', opened_at: 1.day.ago)
    merged(4, loc: 10, merged_at: Time.utc(2026, 9, 1))

    get pull_requests_path(range: '30d', deployed: false)

    assert_equal ['#2'], listed_numbers
  end

  test 'the pull request list filtered to reviewed shows pull requests opened in the range that got a review, ' \
       'slowest first review first' do
    sign_in_as(users(:alice))
    opened(1, at: Time.utc(2026, 12, 1, 10), first_reviewed_after: 2.hours)
    opened(2, at: Time.utc(2026, 12, 2, 10), first_reviewed_after: 20.hours)
    opened(3, at: Time.utc(2026, 12, 3, 10))
    opened(4, at: Time.utc(2026, 9, 1, 10), first_reviewed_after: 50.hours)

    get pull_requests_path(range: '30d', reviewed: true, sort: 'first_review')

    assert_equal ['#2', '#1'], listed_numbers
    assert_equal(['20 h', '2 h'], css_select('#pull-requests td[data-label="First review"]').map { it.text.strip })
  end

  test 'on a sorted list the current column header reverses the order and another column header sorts by that column' do
    sign_in_as(users(:alice))
    [100, 900, 500].each.with_index(1) { |loc, number| merged(number, loc:, merged_at: Time.utc(2026, 12, 2 * number)) }

    get pull_requests_path(range: '30d', sort: 'opened_at', dir: 'desc')
    get css_select('th a').find { it.text == 'Opened' }['href']
    reversed = listed_numbers
    get css_select('th a').find { it.text == 'Lines' }['href']

    assert_equal [['#1', '#2', '#3'], ['#2', '#3', '#1']], [reversed, listed_numbers]
  end

  test 'an unknown sort column falls back to merged date' do
    sign_in_as(users(:alice))
    merged(1, loc: 900, merged_at: Time.utc(2026, 12, 1))
    merged(2, loc: 10, merged_at: Time.utc(2026, 12, 3))

    get pull_requests_path(range: '30d', sort: 'id;DROP TABLE pull_requests')

    assert_response :success
    assert_equal ['#2', '#1'], listed_numbers
  end

  test 'the deployed pull request list sorted by lead time shows 50 rows and its second page shows the rest ' \
       'with the same sort' do
    sign_in_as(users(:alice))
    insert_shipped_pull_requests(51)

    get pull_requests_path(deployed: true, sort: 'lead_time')
    first_page = [listed_numbers.size, css_select('#pull-requests tbody tr td:last-child').first.text.strip]
    get pull_requests_path(deployed: true, sort: 'lead_time', page: 2)

    # lead times 1 to 51 h: page 1 opens on 51 h ("2.1 d"), page 2 holds only the 1 h row
    assert_equal [50, '2.1 d'], first_page
    assert_equal ['#1'], listed_numbers
    assert_select 'a[rel=prev][href*="deployed=true"][href*="sort=lead_time"]'
  end

  test 'a page number past the end does not answer 500' do
    sign_in_as(users(:alice))
    merged(1, loc: 10)

    get pull_requests_path(page: 99)

    assert_response :success
  end

  test 'evidence pages require authentication' do
    deployment = Deployment.create!(external_id: 'rel-1', deployed_at: 1.day.ago, status: 'succeeded')

    locations = [pull_requests_path, deployments_path, deployment_path(deployment)].map do |path|
      get path
      response.location
    end

    assert_equal [new_session_url] * 3, locations
  end

  private

  def listed_numbers
    css_select('#pull-requests tbody tr td:first-child a').map { it.text[/#\d+/] }
  end

  def opened(number, at:, first_reviewed_after: nil)
    PullRequest.create!(external_id: "pr-#{number}", number:, title: "PR #{number}", state: 'open', opened_at: at,
                        first_reviewed_at: (at + first_reviewed_after if first_reviewed_after))
  end

  def merged(number, loc:, merged_at: Time.utc(2026, 12, 2))
    PullRequest.create!(external_id: "pr-#{number}", number:, title: "PR #{number}", state: 'closed',
                        opened_at: merged_at - 1.day, merged_at:, additions: loc, deletions: 0)
  end

  def shipped(number, deployment:, lead_time_hours:)
    Commit.create!(sha: "merge-#{number}", deployment:)
    PullRequest.create!(external_id: "pr-#{number}", number:, title: "PR #{number}", state: 'closed',
                        first_commit_at: deployment.deployed_at - lead_time_hours.hours,
                        opened_at: deployment.deployed_at - lead_time_hours.hours,
                        merged_at: deployment.deployed_at - 1.minute, merge_commit_sha: "merge-#{number}")
  end

  def insert_shipped_pull_requests(count)
    deployed_at = Time.utc(2026, 12, 5, 12)
    deployment = Deployment.create!(external_id: 'rel-1', deployed_at:, status: 'succeeded')
    numbers = 1..count
    Commit.insert_all(numbers.map { { sha: "merge-#{it}", deployment_id: deployment.id } }) # rubocop:disable Rails/SkipsModelValidations -- 51 rows, the step asks for insert_all
    PullRequest.insert_all(numbers.map do |number| # rubocop:disable Rails/SkipsModelValidations -- 51 rows, the step asks for insert_all
      { external_id: "pr-#{number}", number:, title: "PR #{number}", state: 'closed', merged_at: deployed_at - 1.minute,
        first_commit_at: deployed_at - number.hours, opened_at: deployed_at - number.hours,
        merge_commit_sha: "merge-#{number}" }
    end)
  end
end
