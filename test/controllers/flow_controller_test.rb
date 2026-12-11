# frozen_string_literal: true

require 'test_helper'

class FlowControllerTest < ActionDispatch::IntegrationTest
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

  private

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
