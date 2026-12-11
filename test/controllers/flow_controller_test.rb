# frozen_string_literal: true

require 'test_helper'

class FlowControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test per planned Verify entry
  setup do
    travel_to Time.utc(2026, 12, 9, 12)
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago)
  end

  test "the Flow page shows time to first review and the top reviewer's share" do
    sign_in_as(users(:bob))
    reviewed_by_carol_and_dave

    get flow_path

    # first reviews after 2 h and 6 h: median 4 h; carol did 2 of 3 reviews: 67%
    assert_select '#tile-time-to-first-review .figure', '4 h'
    assert_select '#reviewer-load h3', 'Top reviewer did 67% of reviews'
  end

  test 'Reviewer load numbers the reviewers and names none' do
    sign_in_as(users(:bob))
    reviewed_by_carol_and_dave

    get flow_path

    assert_select '#reviewer-load', text: /Reviewer 1/
    assert_no_match 'carol', response.body
  end

  test 'for a steward, Reviewer load names the reviewers' do
    sign_in_as_steward
    reviewed_by_carol_and_dave

    get flow_path

    assert_select '#reviewer-load', text: /carol/
  end

  test 'the Review load tiles link to the reviewed pull requests behind their numbers' do
    sign_in_as(users(:bob))
    reviewed_by_carol_and_dave

    get flow_path(range: '30d')

    %w[time-to-first-review review-rounds].each do |tile|
      assert_select "#tile-#{tile} a[href=?]", '/pull_requests?range=30d&reviewed=true&sort=first_review',
                    text: 'See 2 reviewed PRs'
    end
  end

  test 'the review queue lists open unreviewed pull requests, longest wait first, ' \
       'with the wait in the duration format' do
    sign_in_as(users(:bob))
    pull_request(1, opened_at: 5.hours.ago)
    pull_request(2, opened_at: 3.days.ago)
    pull_request(3, opened_at: 40.minutes.ago)
    pull_request(4, opened_at: 2.days.ago, first_reviewed_at: 1.day.ago, title: 'Reviewed one')
    pull_request(5, opened_at: 2.days.ago, draft: true, title: 'Draft one')
    pull_request(6, opened_at: 2.days.ago, state: 'closed', merged_at: 1.day.ago, title: 'Merged one')

    get flow_path

    assert_equal(['3.0 d', '5 h', '40 min'], css_select('#review-queue tbody tr td:last-child').map { it.text.strip })
    assert_no_match(/Reviewed one|Draft one|Merged one/, response.body)
  end

  test 'the cycle time panel shows coding time from first commits when Jira is not connected' do
    sign_in_as(users(:bob))
    pull_request(1, first_commit_at: Time.utc(2026, 12, 1, 8), opened_at: Time.utc(2026, 12, 1, 12),
                    merged_at: Time.utc(2026, 12, 1, 20), state: 'closed')

    get flow_path

    assert_select '#cycle-time dd.figure-sm', '4 h'
    assert_select '#cycle-time', text: /Connect Jira/, count: 0
  end

  test 'a member is asked to connect GitHub with no link to Settings' do
    ProviderConnection.for('github').update!(enabled: false)
    sign_in_as(users(:bob))
    get flow_path

    assert_select '#cycle-time p', text: /Connect GitHub to measure cycle time\./
    assert_select 'a[href^="/settings"]', count: 0

    sign_in_as_admin users(:bob)
    get flow_path

    assert_select '#cycle-time p a', text: 'Open Settings'
  end

  test 'the PRs with no issue tile shows the share, its sample and a link to those pull requests' do
    connect_jira
    sign_in_as(users(:bob))
    [nil, nil, 'OAR-1', 'OAR-2', 'OAR-3'].each.with_index(1) do |key, number|
      pull_request(number, opened_at: Time.utc(2026, 12, 1, 9), merged_at: Time.utc(2026, 12, 2, 9), state: 'merged',
                           jira_issue_key: key)
    end

    get flow_path(range: '30d')

    assert_select '#tile-prs-with-no-issue .figure', '40%'
    assert_select '#tile-prs-with-no-issue', text: /2 of 5 merged PRs/
    assert_select '#tile-prs-with-no-issue a[href=?]', '/pull_requests?no_issue=true&range=30d',
                  text: 'See 2 PRs with no issue'
  end

  test 'without a Jira connection Flow shows one line asking to connect Jira and no issue tile' do
    sign_in_as(users(:bob))

    get flow_path

    assert_select 'p', text: /Connect Jira to see/, count: 1
    assert_select '#tile-prs-with-no-issue', count: 0
  end

  test 'the bounced issues tile shows the share of completed issues that bounced and links to them' do
    connect_jira
    sign_in_as(users(:bob))
    5.times do |index|
      issue = Issue.create!(external_id: "OAR-#{index}", status: 'Done', completed_at: Time.utc(2026, 12, 5))
      issue.status_changes.create!(external_id: "#{index}-1", from_status: 'To Do', to_status: 'In Progress',
                                   changed_at: Time.utc(2026, 12, 2))
      next unless index < 2

      issue.status_changes.create!(external_id: "#{index}-2", from_status: 'In Progress', to_status: 'To Do',
                                   changed_at: Time.utc(2026, 12, 3))
    end

    get flow_path(range: '30d')

    assert_select '#tile-bounced-issues .figure', '40%'
    assert_select '#tile-bounced-issues', text: /2 of 5 issues completed/
    assert_select '#tile-bounced-issues a[href=?]', '/issues?bounced=true&range=30d', text: 'See 2 bounced issues'
  end

  test 'time in status lists each status with its median in the duration format and links to the issues behind it' do
    connect_jira
    sign_in_as(users(:bob))
    issue = Issue.create!(external_id: 'OAR-1', status: 'Done', completed_at: Time.utc(2026, 12, 5, 10))
    [['To Do', Time.utc(2026, 12, 2, 9)], ['In Progress', Time.utc(2026, 12, 2, 10)],
     ['Done', Time.utc(2026, 12, 5, 10)]].each_with_index do |(to_status, changed_at), index|
      issue.status_changes.create!(external_id: index.to_s, to_status:, changed_at:)
    end

    get flow_path(range: '30d')

    assert_equal([['To Do', '60 min'], ['In Progress', '3.0 d']],
                 css_select('#time-in-status tbody tr').map { |row| row.css('td').first(2).map { it.text.strip } })
    assert_select '#time-in-status a[href=?]', '/issues?range=30d', text: 'See 1 completed issue'
  end

  test 'time in status says when no completed issue has status history and links to every completed issue' do
    connect_jira
    sign_in_as(users(:bob))
    Issue.create!(external_id: 'OAR-1', status: 'Done', completed_at: Time.utc(2026, 12, 5, 10))
    Issue.create!(external_id: 'OAR-2', status: 'Done', completed_at: Time.utc(2026, 12, 6, 10))

    get flow_path(range: '30d')

    assert_select '#time-in-status', text: /No issue completed between Nov 10 and Dec 9 has status history/
    assert_select '#time-in-status a[href=?]', '/issues?range=30d', text: 'See 2 completed issues'
  end

  private

  def connect_jira
    ProviderConnection.create!(provider: 'jira', enabled: true, last_synced_at: 5.minutes.ago,
                               settings: { 'project_key' => 'OAR' })
  end

  def reviewed_by_carol_and_dave
    first = pull_request(1, opened_at: Time.utc(2026, 12, 1, 10), first_reviewed_at: Time.utc(2026, 12, 1, 12))
    second = pull_request(2, opened_at: Time.utc(2026, 12, 2, 10), first_reviewed_at: Time.utc(2026, 12, 2, 16))
    review(first, 'carol', at: Time.utc(2026, 12, 1, 12))
    review(second, 'carol', at: Time.utc(2026, 12, 2, 16))
    review(second, 'dave', at: Time.utc(2026, 12, 2, 17))
  end

  def pull_request(number, opened_at:, state: 'open', **attributes)
    PullRequest.create!(external_id: "pr-#{number}", number:, title: "PR #{number}", author: 'erin', opened_at:,
                        state:, **attributes)
  end

  def review(pull_request, reviewer, at:)
    pull_request.pr_reviews.create!(external_id: "review-#{PrReview.count + 1}", reviewer:, submitted_at: at,
                                    state: 'APPROVED')
  end
end
