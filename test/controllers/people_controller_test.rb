# frozen_string_literal: true

require 'test_helper'

class PeopleControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- the person page and the People page
  setup do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as_steward(users(:bob))
  end

  test "a person page shows the person's lead time beside the team's, with their sample size " \
       'and a link to their pull requests' do
    alice_and_bob_shipped

    get person_path('alice', range: '30d')

    assert_lead_time_beside_the_team
  end

  test 'a number based on fewer than five pull requests is muted, says what it is based on and has no change line' do
    merged('alice', 1..3, merged_at: Time.utc(2026, 12, 2))
    merged('alice', 4..6, merged_at: Time.utc(2026, 11, 2))
    merged('bob', 7..7, merged_at: Time.utc(2026, 12, 2))
    review(PullRequest.find_by!(number: 7), 'alice')
    review(PullRequest.find_by!(number: 1), 'bob')

    get person_path('alice', range: '30d')

    assert_select '#stat-prs-merged .figure-sm.text-ink-muted', '3'
    assert_select '#stat-prs-merged', text: /Based on 3 PRs/
    assert_no_match(/prior|faster|slower|trend/, css_select('#stat-prs-merged').text)
  end

  test "the reviewer half counts reviews of other people's pull requests and links to them" do
    merged('alice', 1..1, merged_at: Time.utc(2026, 12, 2))
    merged('bob', 2..2, merged_at: Time.utc(2026, 12, 2))
    alices = PullRequest.find_by!(number: 1)
    3.times { review(alices, 'bob') }
    review(alices, 'alice')
    2.times { review(PullRequest.find_by!(number: 2), 'alice') }

    get person_path('alice', range: '30d')

    # alice reviewed bob's PR twice; her reply on her own PR and bob's three reviews of hers are not hers to count
    assert_select '#stat-reviews-given .figure-sm', '2'
    assert_select '#stat-reviews-given a[href=?]', '/pull_requests?range=30d&reviewer=alice&sort=opened_at', 'See 1 PR'
    assert_select '#stat-first-response a', 'See 1 reviewed PR'
  end

  test "the team's numbers beside a person's leave out bots and excluded logins" do
    ProviderConnection.create!(provider: 'github', settings: { 'excluded_logins' => 'carol' })
    alice_and_bob_shipped
    shipped('dependabot[bot]', 13, deployment: Deployment.last, lead_time_hours: 100)
    shipped('carol', 14, deployment: Deployment.last, lead_time_hours: 100)

    get person_path('alice', range: '30d')

    assert_select '#stat-lead-time', text: /Team: 20 h/
  end

  test 'a bot or excluded login has no person page' do
    ProviderConnection.create!(provider: 'github', settings: { 'excluded_logins' => 'carol' })
    merged('dependabot[bot]', 1..1, merged_at: Time.utc(2026, 12, 2))
    merged('carol', 2..2, merged_at: Time.utc(2026, 12, 2))

    statuses = [person_path('dependabot[bot]'), person_path('carol')].map do |path|
      get path
      response.status
    end

    assert_equal [404, 404], statuses
  end

  test 'an unknown login answers 404' do
    get person_path('nobody')

    assert_response :not_found
  end

  test 'person pages require authentication' do
    sign_out

    get person_path('alice')

    assert_redirected_to root_url
  end

  test 'a member opens their own person page' do
    alice_and_bob_shipped
    sign_in_as(users(:alice))

    get person_path('alice', range: '30d')

    assert_response :success
    assert_lead_time_beside_the_team
  end

  test "for a member another person's page answers 404" do
    alice_and_bob_shipped
    sign_in_as(users(:alice))

    statuses = [person_path('bob'), person_path('nobody')].map do |path|
      get path
      response.status
    end

    assert_equal [404, 404], statuses
  end

  test "a person page shows churn on the person's pull requests beside the team's" do
    with_files(merged('alice', 1..1, merged_at: Time.utc(2026, 11, 15)), 'a.rb' => [100, 0])
    with_files(merged('bob', 2..2, merged_at: Time.utc(2026, 11, 15)), 'b.rb' => [100, 0])
    with_files(merged('bob', 3..3, merged_at: Time.utc(2026, 11, 18)), 'a.rb' => [0, 30])

    get person_path('alice', range: '30d')

    assert_select '#stat-14-day-churn .figure-sm', '30%'
    assert_select '#stat-14-day-churn', text: /Team: 15%/
  end

  test "the churn evidence link opens only the person's pull requests past their 14-day window" do
    merged('alice', 1..1, merged_at: Time.utc(2026, 11, 15))
    merged('alice', 2..2, merged_at: Time.utc(2026, 12, 6))
    get person_path('alice', range: '30d')
    link = css_select('#stat-14-day-churn a').sole

    get link['href']

    assert_equal ['See 1 PR', ['#1']], [link.text, listed_numbers]
  end

  test "a person page shows the person's coding time beside the team's when their Jira account is matched" do # rubocop:disable Minitest/MultipleAssertions -- the figure, its n, the team value and the evidence link
    alice_coding_records(matched: true)

    get person_path('alice', range: '30d')

    assert_select '#stat-coding .figure-sm', '6 h'
    assert_select '#stat-coding', text: /Based on 1 PR/
    assert_select '#stat-coding', text: /Team: 13 h/
    assert_select '#stat-coding a[href*="author=alice"][href*="stage=coding"]'
  end

  test 'a person with no matched Jira account sees coding time from their first commits and is told why' do
    alice_coding_records(matched: false)
    PullRequest.find_each { it.update!(first_commit_at: it.opened_at - 3.hours) }
    users(:bob).update!(admin: true)

    get person_path('alice', range: '30d')

    assert_select '#stat-coding .figure-sm', '3 h'
    assert_select '#stat-coding', text: /No Jira account is matched to alice, so coding time starts at the first commit/
    assert_select '#stat-coding a[href=?]', settings_jira_identities_path, text: 'Match in Settings'
  end

  test 'a steward who is not an admin is told about the missing Jira match with no link to Settings' do
    alice_coding_records(matched: false)
    PullRequest.find_each { it.update!(first_commit_at: it.opened_at - 3.hours) }

    get person_path('alice', range: '30d')

    assert_select '#stat-coding', text: /No Jira account is matched to alice, so coding time starts at the first commit/
    assert_select '#stat-coding a[href=?]', settings_jira_identities_path, count: 0
  end

  test 'a person page shows coding time from first commits when Jira is not connected' do
    PullRequest.create!(external_id: 'pr-1', number: 1, title: 'PR 1', author: 'alice', state: 'closed',
                        first_commit_at: Time.utc(2026, 11, 20, 8), opened_at: Time.utc(2026, 11, 20, 12),
                        merged_at: Time.utc(2026, 11, 20, 17))

    get person_path('alice', range: '30d')

    assert_select '#stat-coding .figure-sm', '4 h'
    assert_select '#stat-coding', text: /Jira/, count: 0
  end

  test 'a member sees cycle time, churn and attribution on their own page, with no link to the Jira accounts page' do # rubocop:disable Minitest/MultipleAssertions -- each M4 block, then the missing link
    alice_coding_records(matched: false)
    AttributionRule.create!(matcher: 'pr_label', pattern: 'ai-assisted', attribution: :ai_assisted)
    sign_in_as(users(:alice))

    get person_path('alice', range: '30d')

    assert_select '#stat-pickup .figure-sm', '2 h'
    assert_select '#stat-14-day-churn', text: /Team:/
    assert_select '#stat-attribution', text: /Unknown 2/
    assert_select '#stat-coding', text: /No Jira account is matched/
    assert_select 'a[href=?]', settings_jira_identities_path, count: 0
  end

  test 'a person with a Jira account match sees their issues in progress with a link to them, ' \
       'and a person without one sees no such line' do
    JiraIdentity.create!(account_id: 'acc-alice', github_login: 'alice')
    Issue.create!(external_id: 'OAR-1', status: 'In Progress', assignee_account_id: 'acc-alice', started_at: 8.days.ago)
    Issue.create!(external_id: 'OAR-2', status: 'In Progress', assignee_account_id: 'acc-alice', started_at: 1.day.ago)
    Issue.create!(external_id: 'OAR-3', status: 'In Progress', assignee_account_id: 'acc-carol', started_at: 1.day.ago)
    merged('alice', [1], merged_at: Time.utc(2026, 12, 2))
    merged('carol', [2], merged_at: Time.utc(2026, 12, 2))

    get person_path('alice', range: '30d')

    assert_select '#in-progress-line', text: /2 issues in progress, 1 with no PR activity for 5 days or more\./
    assert_select '#in-progress-line a[href=?]', '/in_progress?assignee=alice&range=30d',
                  text: 'See 2 issues in progress'

    get person_path('carol', range: '30d')

    assert_select '#in-progress-line', count: 0
  end

  test "the People page lists each person's merged PRs in rows sorted by name, whatever the counts" do # rubocop:disable Minitest/MultipleAssertions -- the order, the marked header, the link and the Team row
    merged('alice', 1..1, merged_at: Time.utc(2026, 12, 2))
    merged('Bob', 2..4, merged_at: Time.utc(2026, 12, 2))
    merged('carol', 5..6, merged_at: Time.utc(2026, 12, 2))

    get people_path(range: '30d')

    assert_equal %w[alice Bob carol], person_rows
    assert_select 'th[aria-sort=ascending]', 'Person'
    assert_select 'tr[data-person=alice] td[data-label="PRs merged"] a[href=?]',
                  '/pull_requests?author=alice&range=30d', 'See 1 PR'
    assert_select 'tr[data-team] td[data-label="PRs merged"]', text: /\A\s*2\s*Median per person\s*\z/
  end

  test 'the People page sorts rows by a column, most first or fewest first, ties by name, under the Team row' do # rubocop:disable Minitest/MultipleAssertions -- each direction's order, the marked header and the pinned Team row
    merged('alice', 1..1, merged_at: Time.utc(2026, 12, 2))
    merged('Bob', 2..4, merged_at: Time.utc(2026, 12, 2))
    merged('carol', 5..5, merged_at: Time.utc(2026, 12, 2))

    get people_path(range: '30d', sort: 'merged')

    assert_equal %w[Bob alice carol], person_rows
    assert_select 'th[aria-sort=descending]', 'PRs merged'
    assert_select 'tbody tr:first-child[data-team]'

    get people_path(range: '30d', sort: 'merged', dir: 'asc')

    assert_equal %w[alice carol Bob], person_rows
  end

  test 'on the People page a person with no value in the sorted column comes last in either direction' do
    merged('alice', 1..1, merged_at: Time.utc(2026, 12, 2)).each { it.update!(additions: 300) }
    merged('bob', 2..2, merged_at: Time.utc(2026, 12, 2))
    review(PullRequest.find_by!(number: 1), 'carol')

    get people_path(range: '30d', sort: 'pr_size')

    assert_equal %w[alice bob carol], person_rows

    get people_path(range: '30d', sort: 'pr_size', dir: 'asc')

    assert_equal %w[bob alice carol], person_rows
  end

  test 'the People page sorts rows by a cycle time stage, longest first, a person with no merged PRs last' do
    merged('alice', 1..1, merged_at: Time.utc(2026, 12, 2)).sole.update!(first_reviewed_at: Time.utc(2026, 12, 1, 2))
    merged('bob', 2..2, merged_at: Time.utc(2026, 12, 2)).sole.update!(first_reviewed_at: Time.utc(2026, 12, 1, 10))
    review(PullRequest.find_by!(number: 1), 'carol')

    get people_path(range: '30d', sort: 'pickup')

    assert_equal %w[bob alice carol], person_rows
  end

  test 'on the People page a person whose value comes from fewer than 5 PRs ranks after the rest in either direction' do
    merged('alice', 1..1, merged_at: Time.utc(2026, 12, 2)).each { it.update!(additions: 300) }
    merged('bob', 2..6, merged_at: Time.utc(2026, 12, 2))
    merged('carol', 7..11, merged_at: Time.utc(2026, 12, 2)).each { it.update!(additions: 100) }
    merged('erin', 12..12, merged_at: Time.utc(2026, 12, 2)).each { it.update!(additions: 1) }
    review(PullRequest.find_by!(number: 1), 'dave')

    get people_path(range: '30d', sort: 'pr_size')

    assert_equal %w[carol bob alice erin dave], person_rows

    get people_path(range: '30d', sort: 'pr_size', dir: 'asc')

    assert_equal %w[bob carol erin alice dave], person_rows
  end

  test "for a member the People page answers 404 and the nav has no link to it, and a steward's nav links to it " \
       'with the range' do
    get delivery_path(range: '90d')

    assert_select 'nav a[href=?]', '/people?range=90d'

    sign_in_as(users(:alice))
    get people_path

    assert_response :not_found

    get delivery_path

    assert_select 'nav a[href^="/people"]', count: 0
  end

  test "changing the range changes the People page's counts" do
    merged('alice', 1..1, merged_at: Time.utc(2026, 12, 8))
    merged('alice', 2..2, merged_at: Time.utc(2026, 11, 20))

    get people_path(range: '7d')

    assert_select 'tr[data-person=alice] td[data-label="PRs merged"] a', 'See 1 PR'

    get people_path(range: '30d')

    assert_select 'tr[data-person=alice] td[data-label="PRs merged"] a', 'See 2 PRs'
  end

  test 'a bot or excluded login has no row on the People page' do
    ProviderConnection.create!(provider: 'github', settings: { 'excluded_logins' => 'carol' })
    merged('dependabot[bot]', 1..1, merged_at: Time.utc(2026, 12, 2))
    merged('carol', 2..2, merged_at: Time.utc(2026, 12, 2))
    merged('alice', 3..3, merged_at: Time.utc(2026, 12, 2))

    get people_path(range: '30d')

    assert_equal %w[alice], person_rows
  end

  test "a person's merged PRs state the change beside the figure, and the key states the period once" do
    merged('alice', 1..6, merged_at: Time.utc(2026, 12, 2))
    merged('alice', 7..11, merged_at: Time.utc(2026, 11, 2))

    get people_path(range: '30d')

    assert_select 'tr[data-person=alice] td[data-label="PRs merged"]', text: /\A\s*6\s+Up 20%\s+See 6 PRs\s*\z/
    assert_select '#people', text: /Changes compare with the prior 30 days/
  end

  test 'the key leaves the period out when no one has enough merged PRs or reviews to show a change' do
    merged('alice', 1..4, merged_at: Time.utc(2026, 12, 2))

    get people_path(range: '30d')

    assert_select 'tr[data-person=alice]'
    assert_no_match(/Changes compare/, css_select('#people').text)
  end

  test "the People page counts each person's reviews of other people's PRs and links to the PRs reviewed" do
    merged('alice', 1..1, merged_at: Time.utc(2026, 12, 2))
    merged('bob', 2..2, merged_at: Time.utc(2026, 12, 2))
    alices = PullRequest.find_by!(number: 1)
    3.times { review(alices, 'bob') }
    review(alices, 'alice')
    2.times { review(PullRequest.find_by!(number: 2), 'alice') }

    get people_path(range: '30d')

    # alice reviewed bob's PR twice; her reply on her own PR is not a review given
    assert_select 'tr[data-person=alice] td[data-label="Reviews given"] .tabular', '2'
    assert_select 'tr[data-person=alice] td[data-label="Reviews given"] a[href=?]',
                  '/pull_requests?range=30d&reviewer=alice&sort=opened_at', 'See 1 PR'
    assert_select 'tr[data-person=bob] td[data-label="Reviews given"] .tabular', '3'
  end

  test 'a person who only reviewed has a row with no merged PRs' do
    review(merged('alice', 1..1, merged_at: Time.utc(2026, 12, 2)).sole, 'carol')

    get people_path(range: '30d')

    assert_select 'tr[data-person=carol] td[data-label="PRs merged"]', text: /None in this range/
    assert_select 'tr[data-person=carol] td[data-label="PRs merged"] a', count: 0
  end

  test "the People page shows each person's stage medians, coding time from their own issue, under the team's" do
    alice_coding_records(matched: true)

    get people_path(range: '30d')

    assert_select 'tr[data-person=alice] td[data-label="Coding"]', text: /6 h/
    assert_select 'tr[data-person=alice] th', text: /Based on 2 PRs/
    assert_select 'tr[data-team] td[data-label="Coding"]', text: /13 h/
  end

  test "the People page shows each person's churn beside the team's" do
    with_files(merged('alice', 1..1, merged_at: Time.utc(2026, 11, 15)), 'a.rb' => [100, 0])
    with_files(merged('bob', 2..2, merged_at: Time.utc(2026, 11, 15)), 'b.rb' => [100, 0])
    with_files(merged('bob', 3..3, merged_at: Time.utc(2026, 11, 18)), 'a.rb' => [0, 30])

    get people_path(range: '30d')

    assert_select 'tr[data-person=alice] td[data-label="14-day churn"]', text: /30%/
    assert_select 'tr[data-person=bob] td[data-label="14-day churn"]', text: /0%/
    assert_select 'tr[data-team] td[data-label="14-day churn"]', text: /15%/
  end

  test 'a median over fewer than five PRs is muted and says what it is based on' do # rubocop:disable Minitest/MultipleAssertions -- the full value, the muted value and its n
    merged('alice', 1..5, merged_at: Time.utc(2026, 12, 2))
    merged('bob', 6..6, merged_at: Time.utc(2026, 12, 2))

    get people_path(range: '30d')

    assert_select 'tr[data-person=alice] td[data-label="PR size"]', text: /10 lines/
    assert_select 'tr[data-person=alice] td[data-label="PR size"] .text-ink-muted', count: 0
    assert_select 'tr[data-person=bob] td[data-label="PR size"] .text-ink-muted', '10 lines'
    assert_select 'tr[data-person=bob] th', text: /Based on 1 PR/
  end

  test "the People page shows each person's merged PRs per attribution, and a notice in their place " \
       'until rules exist' do
    merged('alice', 1..2, merged_at: Time.utc(2026, 12, 2)).each { it.update!(attribution: :human) }
    merged('alice', 3..3, merged_at: Time.utc(2026, 12, 2)).sole.update!(attribution: :agent)

    get people_path(range: '30d')

    assert_select '#people', text: /Every PR is Unknown until attribution rules exist/
    assert_select 'td[data-label="Attribution"]', count: 0

    AttributionRule.create!(matcher: 'pr_label', pattern: 'ai-assisted', attribution: :ai_assisted)
    get people_path(range: '30d')

    # counts of zero are left out of the text
    assert_select 'tr[data-person=alice] td[data-label="Attribution"]', text: /\A\s*Human 2, Agent 1\s*\z/
  end

  test 'the attribution filter narrows PRs merged but not attribution, and the Sample size definition says so' do
    merged('alice', 1..2, merged_at: Time.utc(2026, 12, 2)).each { it.update!(attribution: :human) }
    merged('alice', 3..3, merged_at: Time.utc(2026, 12, 2)).sole.update!(attribution: :agent)
    AttributionRule.create!(matcher: 'pr_label', pattern: 'ai-assisted', attribution: :ai_assisted)

    get people_path(range: '30d', attribution: 'agent')

    assert_select 'tr[data-person=alice] td[data-label="PRs merged"] a', 'See 1 PR'
    assert_select 'tr[data-person=alice] td[data-label="Attribution"]', text: /\A\s*Human 2, Agent 1\s*\z/
    assert_select 'dt:contains("Sample size") + dd',
                  'Cycle time and PR size are over the PRs counted under PRs merged, and that link opens them.'
  end

  test 'the People page requires authentication' do
    sign_out

    get people_path

    assert_redirected_to root_url
  end

  private

  def assert_lead_time_beside_the_team
    assert_select '#stat-lead-time .figure-sm', '10 h'
    assert_select '#stat-lead-time', text: /5 PRs/
    assert_select '#stat-lead-time', text: /Team: 20 h/
    assert_select '#stat-lead-time a[href*="author=alice"][href*="deployed=true"]'
  end

  # alice ships 5 PRs at 10 h; bob ships 7, one at 10 h and six at 30 h.
  # The team's 12 lead times sort to six 10 h and six 30 h: median (10 + 30) / 2 = 20 h.
  def alice_and_bob_shipped
    deployment = Deployment.create!(external_id: 'rel-1', deployed_at: Time.utc(2026, 12, 5, 12), status: 'succeeded',
                                    environment: 'production')
    (1..5).each { shipped('alice', it, deployment:, lead_time_hours: 10) }
    shipped('bob', 6, deployment:, lead_time_hours: 10)
    (7..12).each { shipped('bob', it, deployment:, lead_time_hours: 30) }
    review(PullRequest.find_by!(number: 1), 'bob')
    review(PullRequest.find_by!(number: 7), 'alice')
  end

  def shipped(author, number, deployment:, lead_time_hours:)
    Commit.create!(sha: "merge-#{number}", deployment:)
    PullRequest.create!(external_id: "pr-#{number}", number:, title: "PR #{number}", author:, state: 'closed',
                        first_commit_at: deployment.deployed_at - lead_time_hours.hours,
                        opened_at: deployment.deployed_at - lead_time_hours.hours,
                        merged_at: deployment.deployed_at - 1.minute, merge_commit_sha: "merge-#{number}")
  end

  def merged(author, numbers, merged_at:)
    numbers.map do |number|
      PullRequest.create!(external_id: "pr-#{number}", number:, title: "PR #{number}", author:, state: 'closed',
                          opened_at: merged_at - 1.day, merged_at:, additions: 10, deletions: 0)
    end
  end

  def with_files(pull_requests, files)
    files.each do |path, (additions, deletions)|
      pull_requests.each { it.pull_request_files.create!(path:, additions:, deletions:) }
    end
  end

  # alice merges two PRs: 6 h of coding on an issue assigned to her, 20 h on one assigned to bob.
  def alice_coding_records(matched:)
    ProviderConnection.create!(provider: 'jira', enabled: true)
    JiraIdentity.create!(account_id: 'acc-alice', github_login: 'alice') if matched
    JiraIdentity.create!(account_id: 'acc-bob', github_login: 'bob')
    coded(1, coding_hours: 6, assignee_account_id: 'acc-alice')
    coded(2, coding_hours: 20, assignee_account_id: 'acc-bob')
  end

  def coded(number, coding_hours:, assignee_account_id:)
    opened_at = Time.utc(2026, 11, 20, 12)
    Issue.create!(external_id: "OAR-#{number}", started_at: opened_at - coding_hours.hours, assignee_account_id:)
    pull_request = PullRequest.create!(external_id: "pr-#{number}", number:, title: "PR #{number}", author: 'alice',
                                       state: 'closed', opened_at:, first_reviewed_at: opened_at + 2.hours,
                                       merged_at: opened_at + 5.hours, jira_issue_key: "OAR-#{number}")
    pull_request.pull_request_files.create!(path: "app/file_#{number}.rb", additions: 10)
  end

  def person_rows
    css_select('tr[data-person]').pluck('data-person')
  end

  def listed_numbers
    css_select('#pull-requests tbody tr td:first-child a').map { it.text[/#\d+/] }
  end

  def review(pull_request, reviewer)
    pull_request.pr_reviews.create!(external_id: "review-#{PrReview.count + 1}", reviewer:, state: 'approved',
                                    submitted_at: pull_request.opened_at + 1.hour)
  end
end
