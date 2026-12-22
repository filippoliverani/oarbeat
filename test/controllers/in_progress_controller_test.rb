# frozen_string_literal: true

require 'test_helper'

class InProgressControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test per planned Verify entry
  setup do
    travel_to Time.utc(2026, 12, 9, 12)
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago,
                               settings: { 'repo' => 'acme/shop' })
    ProviderConnection.create!(provider: 'jira', enabled: true, last_synced_at: 5.minutes.ago,
                               settings: { 'project_key' => 'OAR', 'site_url' => 'https://acme.atlassian.net' })
  end

  test 'the In progress page lists an issue with its pull requests and each one\'s state' do
    sign_in_as(users(:bob))
    issue('OAR-1')
    pull_request(1, key: 'OAR-1', title: 'Retry webhooks')
    pull_request(2, key: 'OAR-1', title: 'Log retries', draft: true)

    get in_progress_path

    assert_select '#issues-in-progress li', text: /OAR-1 Issue OAR-1/
    assert_select '#issues-in-progress li li', text: /#1 Retry webhooks.*Waiting for first review/m
    assert_select '#issues-in-progress li li', text: /#2 Log retries.*Draft/m
  end

  test "a pull request in Flow's review queue reads Waiting for first review on the In progress page" do
    sign_in_as(users(:bob))
    issue('OAR-1')
    pull_request(1, key: 'OAR-1', title: 'Retry webhooks')

    get flow_path

    assert_select '#review-queue', text: /Retry webhooks/

    get in_progress_path

    assert_select '#issues-in-progress li li', text: /Retry webhooks.*Waiting for first review/m
  end

  test 'for a member only their own name links to a person on the In progress page' do
    sign_in_as(users(:bob))
    issue('OAR-1')
    pull_request(1, key: 'OAR-1', author: users(:bob).github_login)
    pull_request(2, key: 'OAR-1', author: 'carol')

    get in_progress_path

    assert_select "a[href^='/people/#{users(:bob).github_login}']"
    assert_select "a[href^='/people/carol']", count: 0
  end

  test 'without a Jira connection the page asks to connect Jira and still lists open pull requests' do
    ProviderConnection.for('jira').update!(enabled: false)
    sign_in_as(users(:bob))
    pull_request(1, key: nil, title: 'Retry webhooks')

    get in_progress_path

    assert_select 'p', text: /Connect Jira to see issues in progress\./
    assert_select 'p', text: /\d+ issues? in progress/, count: 0
    assert_select '#other-pull-requests li', text: /Retry webhooks/
  end

  test 'an open pull request whose head commit has a failed check reads CI failing, ' \
       'and one with no stored result shows no CI pill' do
    sign_in_as(users(:bob))
    issue('OAR-1')
    pull_request(1, key: 'OAR-1', title: 'Retry webhooks', head_sha: 'h1')
    pull_request(2, key: 'OAR-1', title: 'Log retries', head_sha: 'h2')
    check('h1', 'failure')

    get in_progress_path

    assert_select '#issues-in-progress li li', text: /Retry webhooks.*CI failing/m
    assert_select '#issues-in-progress li li', text: /Log retries/ do |rows|
      assert_no_match(/CI /, rows.sole.text)
    end
  end

  test 'a pull request waiting for a first review or with CI failing is marked for attention, ' \
       'and an approved one with CI passed is not' do
    sign_in_as(users(:bob))
    issue('OAR-1')
    pull_request(1, key: 'OAR-1', head_sha: 'h1')
    approved = pull_request(2, key: 'OAR-1', head_sha: 'h2', first_reviewed_at: 1.day.ago)
    approved.pr_reviews.create!(external_id: 'review-1', reviewer: 'dave', state: 'approved', submitted_at: 1.day.ago)
    check('h1', 'failure')
    check('h2', 'success')

    get in_progress_path

    assert_equal(['Waiting for first review', 'CI failing'],
                 css_select('#issues-in-progress [data-attention]').map { it.text.strip })
  end

  test "a bot's open pull request with no issue is not listed" do
    sign_in_as(users(:bob))
    pull_request(1, key: nil, title: 'Bump rails', author: 'dependabot[bot]')
    pull_request(2, key: nil, title: 'Retry webhooks')

    get in_progress_path

    assert_select '#other-pull-requests li', count: 1, text: /Retry webhooks/
  end

  test 'with GitHub not connected the page asks once to connect GitHub and no issue says No PR yet' do
    ProviderConnection.for('github').update!(enabled: false)
    sign_in_as(users(:bob))
    issue('OAR-1')
    issue('OAR-2')

    get in_progress_path

    assert_select 'p', text: /Connect GitHub to see each issue's PRs\./, count: 1
    assert_no_match 'No PR yet', response.body
  end

  test 'the lead line counts the pull requests waiting for a first review and with CI failing, ' \
       'and drops a clause at zero' do
    sign_in_as(users(:bob))
    issue('OAR-1')
    issue('OAR-2')
    pull_request(1, key: 'OAR-1')
    pull_request(2, key: 'OAR-1')
    reviewed = pull_request(3, key: 'OAR-2', head_sha: 'h3', first_reviewed_at: 1.day.ago)
    check(reviewed.head_sha, 'failure')

    get in_progress_path

    assert_select 'p', text: '2 issues in progress. 2 PRs are waiting for a first review and 1 has CI failing.'

    PullRequest.where(number: [1, 2]).update_all(first_reviewed_at: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations -- moves both out of the review queue
    get in_progress_path

    assert_select 'p', text: '2 issues in progress. 1 PR has CI failing.'
  end

  test 'the In progress page requires authentication' do
    get in_progress_path

    assert_redirected_to root_url
  end

  test 'an issue with no PR activity past the threshold says so, and the stale filter lists only those' do
    sign_in_as(users(:bob))
    issue('OAR-1', started_at: 8.days.ago)
    pull_request(1, key: 'OAR-1').update!(opened_at: 7.days.ago)
    issue('OAR-2', started_at: 1.day.ago)

    get in_progress_path

    assert_select '#issues-in-progress li', text: /No PR activity for 7\.0 d\./
    assert_select 'p', text: /2 issues in progress, 1 with no PR activity for 5 days or more\./

    get in_progress_path(stale: true)

    assert_equal(['OAR-1'], css_select('#issues-in-progress > ul > li').map { it.text[/OAR-\d+/] })
  end

  test 'for a member the page filtered by their own login answers, and by any other login answers 404' do
    sign_in_as(users(:bob))

    get in_progress_path(assignee: users(:bob).github_login)

    assert_response :success

    get in_progress_path(assignee: 'carol')

    assert_response :not_found
  end

  test "for a steward the page filtered by a login lists that person's issues" do
    sign_in_as_steward(users(:bob))
    JiraIdentity.create!(account_id: 'acc-carol', display_name: 'Carol Example', github_login: 'carol')
    issue('OAR-1', assignee_account_id: 'acc-carol')
    issue('OAR-2', assignee_account_id: 'acc-dave')

    get in_progress_path(assignee: 'carol')

    assert_select 'h1', 'In progress: carol'
    assert_equal(['OAR-1'], css_select('#issues-in-progress > ul > li').map { it.text[/OAR-\d+/] })
  end

  test 'the largest open PRs are listed with their lines changed, state, ' \
       'and a link to Hotspots when they change one' do
    sign_in_as(users(:bob))
    merged = PullRequest.create!(external_id: 'pr-1', number: 1, author: 'carol', state: 'merged',
                                 opened_at: 5.days.ago, merged_at: 4.days.ago)
    merged.pull_request_files.create!(path: 'app/models/order.rb', additions: 10, deletions: 0)
    pull_request(7, key: nil, author: 'alice', additions: 300, deletions: 100)
      .pull_request_files.create!(path: 'app/models/order.rb', additions: 300, deletions: 100)
    pull_request(8, key: nil, additions: 15, deletions: 5)
      .pull_request_files.create!(path: 'app/other.rb', additions: 15, deletions: 5)

    get in_progress_path(range: '30d')

    assert_select '#largest-open-prs tbody tr:nth-child(1)', text: /#7.*400.*\+300.*Waiting for first review/m
    assert_select '#largest-open-prs tbody tr:nth-child(1) a[href=?]', '/code_health?range=30d#hotspots',
                  text: 'Changes 1 hotspot'
    assert_select '#largest-open-prs tbody tr:nth-child(2)', text: /#8.*None/m
  end

  test 'a file with the path of a hotspot in another repository is not counted as a hotspot' do
    sign_in_as(users(:bob))
    merged = PullRequest.create!(external_id: 'pr-1', number: 1, author: 'carol', state: 'merged',
                                 repository: 'acme/shop', opened_at: 5.days.ago, merged_at: 4.days.ago)
    merged.pull_request_files.create!(path: 'app/models/order.rb', additions: 10, deletions: 0)
    pull_request(7, key: nil, repository: 'acme/api', additions: 30, deletions: 0)
      .pull_request_files.create!(path: 'app/models/order.rb', additions: 30, deletions: 0)
    pull_request(8, key: nil, repository: 'acme/shop', additions: 20, deletions: 0)
      .pull_request_files.create!(path: 'app/models/order.rb', additions: 20, deletions: 0)

    get in_progress_path(range: '30d')

    assert_select '#largest-open-prs tbody tr:nth-child(1)', text: /#7.*None/m
    assert_select '#largest-open-prs tbody tr:nth-child(2)', text: /#8.*Changes 1 hotspot/m
  end

  test 'with no open PRs the section says so' do
    sign_in_as(users(:bob))

    get in_progress_path

    assert_select '#largest-open-prs p', 'No open PRs.'
  end

  private

  def issue(key, status: 'In Progress', started_at: 2.days.ago, **)
    Issue.create!(external_id: key, title: "Issue #{key}", issue_type: 'Story', status:, started_at:, **)
  end

  def pull_request(number, key:, title: "PR #{number}", author: 'carol', **)
    PullRequest.create!(external_id: "pr-#{number}", number:, title:, author:, state: 'open', opened_at: 3.days.ago,
                        jira_issue_key: key, **)
  end

  def check(sha, state)
    CommitCheck.record([{ sha:, kind: 'check_run', name: 'test', state:, external_id: '1', reported_at: 1.hour.ago }])
  end
end
