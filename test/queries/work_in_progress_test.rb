# frozen_string_literal: true

require 'test_helper'

class WorkInProgressTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength -- one test per planned Verify entry
  setup do
    travel_to Time.utc(2026, 12, 9, 12)
    ProviderConnection.create!(provider: 'jira', enabled: true, settings: { 'project_key' => 'OAR' })
  end

  test 'an in-progress issue lists its open and merged pull requests, and an issue in another status is left out' do
    issue('OAR-1')
    issue('OAR-2', status: 'To Do')
    pull_request(1, key: 'OAR-1')
    pull_request(2, key: 'OAR-1', state: 'merged', merged_at: 1.day.ago)
    pull_request(3, key: 'OAR-1', state: 'closed')
    pull_request(4, key: 'OAR-2')

    result = work_in_progress

    assert_equal(['OAR-1'], result.issues.map { it.issue.external_id })
    assert_equal [1, 2], result.issues.sole.pull_requests.map { it.pull_request.number }.sort
  end

  test "a pull request's state is the furthest of draft, waiting for review, in review, changes requested, " \
       'approved, merged and deployed' do
    issue('OAR-1')
    pull_request(1, key: 'OAR-1', draft: true, first_reviewed_at: 2.days.ago)
    pull_request(2, key: 'OAR-1')
    review(pull_request(3, key: 'OAR-1', first_reviewed_at: 2.days.ago), 'bob', 'commented')
    review(pull_request(4, key: 'OAR-1', first_reviewed_at: 2.days.ago), 'bob', 'changes_requested')
    review(pull_request(5, key: 'OAR-1', first_reviewed_at: 2.days.ago), 'bob', 'approved')
    review(pull_request(6, key: 'OAR-1', state: 'merged', merged_at: 1.day.ago, first_reviewed_at: 2.days.ago),
           'bob', 'approved')
    deployed(pull_request(7, key: 'OAR-1', state: 'merged', merged_at: 1.day.ago, merge_commit_sha: 'm7'))

    result = work_in_progress

    assert_equal({ 1 => 'draft', 2 => 'waiting_for_review', 3 => 'in_review', 4 => 'changes_requested',
                   5 => 'approved', 6 => 'merged', 7 => 'deployed' }, states(result))
  end

  test 'an approval followed by a request for changes reads changes requested' do
    issue('OAR-1')
    pull_request = pull_request(1, key: 'OAR-1', first_reviewed_at: 2.days.ago)
    review(pull_request, 'bob', 'approved', at: 2.days.ago)
    review(pull_request, 'dave', 'changes_requested', at: 1.day.ago)

    result = work_in_progress

    assert_equal({ 1 => 'changes_requested' }, states(result))
  end

  test 'a review by the author or a bot does not approve' do
    issue('OAR-1')
    pull_request = pull_request(1, key: 'OAR-1', first_reviewed_at: 2.days.ago)
    review(pull_request, 'bob', 'commented', at: 2.days.ago)
    review(pull_request, 'carol', 'approved', at: 1.day.ago)
    review(pull_request, 'review-bot[bot]', 'approved', at: 1.day.ago)

    result = work_in_progress

    assert_equal({ 1 => 'in_review' }, states(result))
  end

  test 'open pull requests with no issue in progress are listed apart, ' \
       'and a pull request closed without a merge is nowhere' do
    issue('OAR-1')
    issue('OAR-2', status: 'To Do')
    pull_request(1, key: nil, opened_at: 1.day.ago)
    pull_request(2, key: 'OAR-2', opened_at: 3.days.ago)
    pull_request(3, key: nil, state: 'closed')
    pull_request(4, key: nil, state: 'merged', merged_at: 1.day.ago)

    result = work_in_progress

    assert_equal([2, 1], result.other_pull_requests.map { it.pull_request.number })
    assert_empty result.issues.sole.pull_requests
  end

  test "an issue's last activity is the latest of its status change and its pull requests' pushes, commits, " \
       'reviews and merges' do
    status_change(issue('OAR-1'), 'To Do', 'In Progress', 5.days.ago)
    pull_request = pull_request(1, key: 'OAR-1', opened_at: 4.days.ago, head_pushed_at: 3.days.ago)
    pull_request.commits.create!(sha: 'c1', authored_at: 2.days.ago)

    result = work_in_progress

    assert_equal 2.days.ago, result.issues.sole.last_activity_at
  end

  test 'an issue whose latest status change is a bounce carries the status it came back from' do
    issue = issue('OAR-1')
    status_change(issue, 'To Do', 'In Progress', 5.days.ago)
    status_change(issue, 'In Progress', 'In Review', 4.days.ago)
    status_change(issue, 'In Review', 'In Progress', 3.days.ago)

    row = work_in_progress.issues.sole

    assert_equal ['In Review', 3.days.ago], [row.returned_from, row.status_since]
  end

  test 'an issue whose stored history ends in another status than its current one carries no time in status ' \
       'and no returned-from status' do
    ProviderConnection.for('jira').update!(settings: { 'project_key' => 'OAR',
                                                       'in_progress_statuses' => 'In Progress, In Review' })
    issue = issue('OAR-1', status: 'In Review', started_at: 5.days.ago)
    status_change(issue, 'To Do', 'In Progress', 5.days.ago)

    row = work_in_progress.issues.sole

    assert_equal [nil, nil], [row.status_since, row.returned_from]
  end

  test 'an open pull request carries the CI state of its head commit, ' \
       'and a merged one or one with no stored result carries none' do
    issue('OAR-1')
    pull_request(1, key: 'OAR-1', head_sha: 'h1')
    pull_request(2, key: 'OAR-1', state: 'merged', merged_at: 1.day.ago, head_sha: 'h2')
    pull_request(3, key: 'OAR-1', head_sha: 'h3')
    failed_check('h1')
    failed_check('h2')

    result = work_in_progress

    assert_equal({ 1 => 'failing', 2 => nil, 3 => nil },
                 result.issues.sole.pull_requests.to_h { [it.pull_request.number, it.ci] })
  end

  test 'an issue with no pull request activity for longer than the threshold is stale, ' \
       'and a commit inside the threshold clears it' do
    status_change(issue('OAR-1'), 'To Do', 'In Progress', 10.days.ago)
    pull_request(1, key: 'OAR-1', opened_at: 8.days.ago)
    status_change(issue('OAR-2'), 'To Do', 'In Progress', 10.days.ago)
    pull_request(2, key: 'OAR-2', opened_at: 8.days.ago).commits.create!(sha: 'c2', authored_at: 1.day.ago)

    result = work_in_progress

    assert_equal({ 'OAR-1' => true, 'OAR-2' => false }, stale(result))
    assert_equal 1, result.stale_count
  end

  test 'a branch pushed inside the threshold clears the marker though its commits were written before it' do
    status_change(issue('OAR-1'), 'To Do', 'In Progress', 10.days.ago)
    pull_request(1, key: 'OAR-1', opened_at: 9.days.ago, head_pushed_at: 1.day.ago)
      .commits.create!(sha: 'c1', authored_at: 8.days.ago)

    result = work_in_progress

    assert_equal({ 'OAR-1' => false }, stale(result))
  end

  test 'an issue that entered its status inside the threshold is not stale though it has no pull request' do
    status_change(issue('OAR-1'), 'To Do', 'In Progress', 1.day.ago)

    result = work_in_progress

    assert_equal({ 'OAR-1' => false }, stale(result))
  end

  test "with an assignee login only that person's issues and open pull requests are listed, " \
       'through their Jira account match' do
    JiraIdentity.create!(account_id: 'acc-alice', display_name: 'Alice Example', github_login: 'alice')
    issue('OAR-1', assignee: 'Alice Example', assignee_account_id: 'acc-alice')
    issue('OAR-2', assignee: 'Alice Example', assignee_account_id: 'acc-other')
    pull_request(1, key: nil).update!(author: 'alice')
    pull_request(2, key: nil)

    result = work_in_progress(assignee_login: 'alice')

    assert_equal [['OAR-1'], [1]], [result.issues.map { it.issue.external_id },
                                    result.other_pull_requests.map { it.pull_request.number }]
  end

  private

  def work_in_progress(stale_after: 5.days, **)
    WorkInProgress.new(stale_after:, **).call
  end

  def stale(result)
    result.issues.to_h { [it.issue.external_id, it.stale] }
  end

  def states(result)
    result.issues.flat_map(&:pull_requests).to_h { [it.pull_request.number, it.state] }
  end

  def issue(key, status: 'In Progress', **)
    Issue.create!(external_id: key, title: "Issue #{key}", status:, **)
  end

  def status_change(issue, from_status, to_status, changed_at)
    issue.status_changes.create!(external_id: "#{issue.id}-#{changed_at.to_i}", from_status:, to_status:, changed_at:)
  end

  def pull_request(number, key:, state: 'open', opened_at: 5.days.ago, **)
    PullRequest.create!(external_id: "pr-#{number}", number:, title: "PR #{number}", author: 'carol', state:,
                        opened_at:, jira_issue_key: key, **)
  end

  def review(pull_request, reviewer, state, at: 1.day.ago)
    pull_request.pr_reviews.create!(external_id: "review-#{PrReview.count + 1}", reviewer:, state:, submitted_at: at)
  end

  def deployed(pull_request)
    deployment = Deployment.create!(external_id: "rel-#{pull_request.number}", deployed_at: 1.hour.ago,
                                    status: 'succeeded', environment: 'production')
    Commit.create!(sha: pull_request.merge_commit_sha, deployment:)
  end

  def failed_check(sha)
    CommitCheck.record([{ sha:, kind: 'check_run', name: 'test', state: 'failure', external_id: '1',
                          reported_at: 1.hour.ago }])
  end
end
