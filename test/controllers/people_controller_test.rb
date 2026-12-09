# frozen_string_literal: true

require 'test_helper'

class PeopleControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test class for the person page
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

    assert_redirected_to new_session_url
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
    numbers.each do |number|
      PullRequest.create!(external_id: "pr-#{number}", number:, title: "PR #{number}", author:, state: 'closed',
                          opened_at: merged_at - 1.day, merged_at:, additions: 10, deletions: 0)
    end
  end

  def review(pull_request, reviewer)
    pull_request.pr_reviews.create!(external_id: "review-#{PrReview.count + 1}", reviewer:, state: 'approved',
                                    submitted_at: pull_request.opened_at + 1.hour)
  end
end
