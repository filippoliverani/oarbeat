# frozen_string_literal: true

require 'test_helper'

class CodeHealthControllerTest < ActionDispatch::IntegrationTest
  test 'the Code health page shows median PR size and links to the oversized pull requests ' \
       'with the configured threshold' do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:alice))
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago,
                               settings: { 'pr_size_loc_threshold' => '200' })
    [40, 120, 180, 250, 900].each_with_index { |loc, index| merged_pull_request(index + 1, loc:) }

    get code_health_path

    # LOC 40, 120, 180, 250, 900: median 180; over 200 are 250 and 900
    assert_select '#tile-pr-size .figure', '180 lines'
    assert_select '#tile-pr-size a[href=?]', '/pull_requests?over_loc=200&range=30d&sort=loc',
                  text: 'See 2 oversized PRs'
  end

  test 'the PR size chart draws the threshold rule at the threshold, not at the edge of its bin' do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:alice))
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago,
                               settings: { 'pr_size_loc_threshold' => '300' })
    [40, 120, 180, 250, 900].each_with_index { |loc, index| merged_pull_request(index + 1, loc:) }

    get code_health_path

    # five equal-width bins, 300 sits halfway through the third (201–400): 2.5 bins of 20%
    assert_select '#tile-pr-size line[stroke-dasharray][x1=?]', '50.0%'
  end

  test 'the Code health page shows the add-a-rule notice in place of the chart when no rules exist' do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as_steward
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago)
    merged_pull_request(1, loc: 40)

    get code_health_path

    assert_select '#attribution-split .notice', text: /Every PR is Unknown until you add attribution rules/
    assert_select '#attribution-split a[href=?]', '/settings/attribution_rules', text: 'Add a rule'
    assert_select '#attribution-split script', count: 0
  end

  test 'the add-a-rule notice has no Add a rule button for a member, who cannot add rules' do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:bob))
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago)
    merged_pull_request(1, loc: 40)

    get code_health_path

    assert_select '#attribution-split .notice', text: 'Every PR is Unknown until attribution rules are added.'
    assert_select '#attribution-split a', text: 'Add a rule', count: 0
  end

  private

  def merged_pull_request(number, loc:)
    PullRequest.create!(external_id: "pr-#{number}", number:, opened_at: Time.utc(2026, 12, 1), additions: loc,
                        deletions: 0, merged_at: Time.utc(2026, 12, 2), state: 'closed')
  end
end
