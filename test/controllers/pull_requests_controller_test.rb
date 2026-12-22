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

  test 'the reviewer list lists merged PRs before unmerged ones' do
    sign_in_as_steward(users(:bob))
    review(merged(1, loc: 10, author: 'alice'), 'bob')
    unmerged = opened(2, at: Time.utc(2026, 12, 3, 10))
    unmerged.update!(author: 'alice')
    unmerged.pr_reviews.create!(external_id: 'review-unmerged', reviewer: 'bob', state: 'approved',
                                submitted_at: Time.utc(2026, 12, 4))

    get pull_requests_path(range: '30d', reviewer: 'bob')

    assert_equal ['#1', '#2'], listed_numbers
  end

  test 'the current sort column header is the only one with aria-sort and shows its direction' do
    sign_in_as(users(:alice))
    merged(1, loc: 10)

    get pull_requests_path(range: '30d', sort: 'loc', dir: 'asc')

    assert_equal([%w[Lines ascending]], css_select('th[aria-sort]').map { [it.text.strip, it['aria-sort']] })
    assert_select 'th[aria-sort] svg[aria-hidden=true]', 1
  end

  test 'the sort menu names the current sort and links to the reverse' do
    sign_in_as(users(:alice))
    merged(1, loc: 10)

    get pull_requests_path(range: '30d', sort: 'merged_at', dir: 'desc')

    assert_select 'details summary', 'Sorted by Merged, newest first'
    reverse = css_select('details a').find { it.text == 'Merged, oldest first' }['href']

    assert_includes reverse, 'sort=merged_at'
    assert_includes reverse, 'dir=asc'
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

    assert_equal [root_url] * 3, locations
  end

  test "author names in the pull request list link to the person page with the current range, and a bot's name " \
       'is plain text' do
    sign_in_as_steward(users(:bob))
    merged(1, loc: 10, author: 'alice', merged_at: Time.utc(2026, 12, 8))
    merged(2, loc: 10, author: 'dependabot[bot]', merged_at: Time.utc(2026, 12, 8))

    get pull_requests_path(range: '7d')

    assert_select '#pull-requests a[href=?]', '/people/alice?range=7d', text: 'alice'
    assert_select '#pull-requests td[data-label="Author"]', text: 'dependabot[bot]'
    assert_select '#pull-requests td[data-label="Author"] a', count: 1
  end

  test 'the pull request list filtered by reviewer lists the pull requests that person reviewed and not their own' do
    sign_in_as_steward(users(:bob))
    review(merged(1, loc: 10, author: 'bob'), 'alice')
    review(merged(2, loc: 10, author: 'alice'), 'alice')
    merged(3, loc: 10, author: 'bob')

    get pull_requests_path(range: '30d', reviewer: 'alice')

    assert_equal ['#1'], listed_numbers
    assert_select 'h1', 'PRs reviewed by alice'
  end

  test 'the pull request list filtered by reviewer and to opened lists only the opened pull requests ' \
       'that person reviewed' do
    sign_in_as_steward(users(:bob))
    review(merged(1, loc: 10, author: 'bob'), 'alice')
    merged(2, loc: 10, author: 'bob')

    get pull_requests_path(range: '30d', reviewer: 'alice', opened: true, sort: 'opened_at')

    assert_equal ['#1'], listed_numbers
  end

  test 'the pull request list filtered to opened shows pull requests opened in the range, merged or not' do
    sign_in_as(users(:alice))
    opened(1, at: Time.utc(2026, 12, 1, 10))
    merged(2, loc: 10, merged_at: Time.utc(2026, 12, 2))
    PullRequest.create!(external_id: 'pr-3', number: 3, title: 'PR 3', state: 'closed',
                        opened_at: Time.utc(2026, 9, 1), merged_at: Time.utc(2026, 12, 3))

    get pull_requests_path(range: '30d', opened: true, sort: 'opened_at')

    assert_equal ['#1', '#2'], listed_numbers
  end

  test 'for a member only their own name links to a person on the pull request list' do
    sign_in_as(users(:alice))
    merged(1, loc: 10, author: 'alice')
    merged(2, loc: 10, author: 'bob')

    get pull_requests_path(range: '30d')

    assert_select '#pull-requests a[href^="/people/alice"]'
    assert_select '#pull-requests a[href^="/people/bob"]', count: 0
    assert_select '#pull-requests td[data-label="Author"]', text: 'bob'
  end

  test 'for a member the pull request list filtered by their own login answers, and by any other login answers 404' do
    sign_in_as(users(:alice))
    review(merged(1, loc: 10, author: 'alice'), 'bob')
    review(merged(2, loc: 10, author: 'bob'), 'alice')

    statuses = [{ author: 'alice' }, { reviewer: 'alice' }, { author: 'bob' }, { reviewer: 'bob' },
                { author: 'alice', reviewer: 'bob' }, {}].map do |filter|
      get pull_requests_path(range: '30d', **filter)
      response.status
    end
    get pull_requests_path(range: '30d', author: 'alice')

    assert_equal [200, 200, 404, 404, 404, 200], statuses
    assert_equal ['#1'], listed_numbers
  end

  test 'the pull request list for a stage lists pull requests by that stage\'s duration, slowest first' do
    sign_in_as(users(:alice))
    merged(1, loc: 10).update!(first_reviewed_at: Time.utc(2026, 12, 1, 20))
    merged(2, loc: 10).update!(first_reviewed_at: Time.utc(2026, 12, 1, 4))
    merged(3, loc: 10)

    get pull_requests_path(range: '30d', stage: 'review')

    assert_equal ['#2', '#1'], listed_numbers
  end

  test 'the pull request list for a stage is titled by that stage' do
    sign_in_as(users(:alice))

    get pull_requests_path(range: '30d', stage: 'review')

    assert_select 'h1', 'Review time of merged PRs'
    assert_select 'title', /Review time of merged PRs/
  end

  test 'the pull request list for a person\'s coding stage lists only the pull requests whose issue is ' \
       'assigned to them' do
    sign_in_as(users(:alice))
    JiraIdentity.create!(account_id: 'acc-alice', github_login: 'alice')
    JiraIdentity.create!(account_id: 'acc-bob', github_login: 'bob')
    started(merged(1, loc: 10, author: 'alice'), assignee_account_id: 'acc-alice')
    started(merged(2, loc: 10, author: 'alice'), assignee_account_id: 'acc-bob')

    get pull_requests_path(range: '30d', author: 'alice', stage: 'coding')

    assert_equal ['#1'], listed_numbers
  end

  test 'the pull request list filtered by path shows only pull requests that touched that file' do
    sign_in_as(users(:alice))
    merged(1, loc: 10).pull_request_files.create!(path: 'app/models/user.rb', additions: 10)
    merged(2, loc: 10).pull_request_files.create!(path: 'app/models/team.rb', additions: 10)
    merged(3, loc: 10)

    get pull_requests_path(range: '30d', path: 'app/models/user.rb')

    assert_equal ['#1'], listed_numbers
    assert_select 'h1', 'PRs that changed app/models/user.rb'
  end

  test 'the path filter lists only the pull requests of the given repository' do
    sign_in_as(users(:alice))
    ProviderConnection.create!(provider: 'github', settings: { 'repo' => 'acme/shop, acme/api' })
    { 1 => 'acme/shop', 2 => 'acme/api' }.each do |number, repository|
      pull_request = merged(number, loc: 10).tap { it.update!(repository:) }
      pull_request.pull_request_files.create!(path: 'README.md', additions: 1)
    end

    get pull_requests_path(range: '30d', path: 'README.md', repository: 'acme/api')

    assert_equal ['#2'], listed_numbers
  end

  test "the pull request list filtered to no issue lists merged pull requests with no issue key and leaves out bots'" do
    sign_in_as(users(:alice))
    merged(1, loc: 10, author: 'carol')
    merged(2, loc: 10, author: 'carol').update!(jira_issue_key: 'OAR-2')
    merged(3, loc: 10, author: 'dependabot[bot]')
    opened(4, at: Time.utc(2026, 12, 2)).update!(author: 'carol')

    get pull_requests_path(range: '30d', no_issue: true)

    assert_equal ['#1'], listed_numbers
  end

  test "with contributors=true a bot's merged PR is not listed, and the sort links keep the filter" do
    sign_in_as(users(:alice))
    merged(1, loc: 10, author: 'alice')
    merged(2, loc: 10, author: 'dependabot[bot]')

    get pull_requests_path(range: '30d', contributors: true)

    assert_equal ['#1'], listed_numbers
    assert_select 'th a[href*=?]', 'contributors=true'
  end

  test 'a pull request links to its own repository when several are tracked' do
    sign_in_as(users(:alice))
    ProviderConnection.create!(provider: 'github', settings: { 'repo' => 'acme/shop, acme/api' })
    merged(7, loc: 10).update!(repository: 'acme/api')

    get pull_requests_path(range: '30d')

    assert_select '#pull-requests a[href=?]', 'https://github.com/acme/api/pull/7', text: 'api#7 PR 7'
  end

  test 'the list shows only the pull requests of the filtered repository' do
    sign_in_as(users(:alice))
    ProviderConnection.create!(provider: 'github', settings: { 'repo' => 'acme/shop, acme/api' })
    merged(7, loc: 10).update!(repository: 'acme/api')
    merged(8, loc: 10).update!(repository: 'acme/shop')

    get pull_requests_path(range: '30d', repository: 'acme/api')

    assert_equal ['#7'], listed_numbers
  end

  private

  def review(pull_request, reviewer)
    pull_request.pr_reviews.create!(external_id: "review-#{PrReview.count + 1}", reviewer:, state: 'approved',
                                    submitted_at: pull_request.merged_at - 1.hour)
  end

  def started(pull_request, assignee_account_id:)
    key = "OAR-#{pull_request.number}"
    Issue.create!(external_id: key, started_at: pull_request.merged_at - 2.days, assignee_account_id:)
    pull_request.update!(jira_issue_key: key)
  end

  def listed_numbers
    css_select('#pull-requests tbody tr td:first-child a').map { it.text[/#\d+/] }
  end

  def opened(number, at:, first_reviewed_after: nil)
    PullRequest.create!(external_id: "pr-#{number}", number:, title: "PR #{number}", state: 'open', opened_at: at,
                        first_reviewed_at: (at + first_reviewed_after if first_reviewed_after))
  end

  def merged(number, loc:, merged_at: Time.utc(2026, 12, 2), author: nil)
    PullRequest.create!(external_id: "pr-#{number}", number:, title: "PR #{number}", state: 'closed', author:,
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
