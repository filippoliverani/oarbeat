# frozen_string_literal: true

require 'test_helper'

module Settings
  class AttributionRulesControllerTest < ActionDispatch::IntegrationTest
    test 'creating a rule with an invalid regex is rejected with the error shown' do
      sign_in_as_steward(admin: true)

      assert_no_difference -> { AttributionRule.count } do
        post settings_attribution_rules_path,
             params: { attribution_rule: { matcher: 'commit_trailer', pattern: 'claude(', attribution: 'ai_assisted' } }
      end

      assert_response :unprocessable_content
      assert_select '#new_attribution_rule_pattern_error', text: /is not a valid regular expression/
    end

    test 'saving a rule with an invalid regex is rejected with the error shown' do
      sign_in_as_steward(admin: true)
      login_rule = rule(:author_login, 'carol')
      PullRequest.create!(external_id: 'pr-1', number: 1, author: 'carol', merged_at: 1.day.ago)

      patch settings_attribution_rule_path(login_rule), params: { attribution_rule: { pattern: 'carol(' } }

      assert_response :unprocessable_content
      assert_select "##{dom_id(login_rule)}_pattern_error", text: /is not a valid regular expression/
    end

    test 'creating a rule with an unknown attribution is rejected' do
      sign_in_as_steward(admin: true)

      assert_no_difference -> { AttributionRule.count } do
        post settings_attribution_rules_path, params: { attribution_rule: new_rule_params.merge(attribution: 'robot') }
      end

      assert_response :unprocessable_content
    end

    test 'creating a rule enqueues a reclassification' do
      sign_in_as_steward(admin: true)

      post settings_attribution_rules_path,
           params: { attribution_rule: { matcher: 'commit_trailer', pattern: 'claude', attribution: 'ai_assisted' } }

      assert_redirected_to settings_attribution_rules_path
      assert_enqueued_jobs 1, only: ReclassifyAttributionJob
    end

    test 'moving a rule up swaps it with the rule above' do
      sign_in_as_steward(admin: true)
      first = rule(:author_login, 'carol', position: 1)
      second = rule(:commit_trailer, 'claude', position: 2)

      post move_settings_attribution_rule_path(second, direction: 'up')

      assert_equal [second, first], AttributionRule.ordered.to_a
    end

    test 'the rule preview counts merged pull requests only' do
      sign_in_as_steward(admin: true)
      rule(:author_login, '\Acarol\z')
      PullRequest.create!(external_id: 'pr-1', number: 1, author: 'carol', merged_at: 1.day.ago)
      PullRequest.create!(external_id: 'pr-2', number: 2, author: 'carol', state: 'open')

      get settings_attribution_rules_path

      assert_match 'Matches 1 of the last 200 merged PRs', response.body
    end

    test 'an admin who is not a steward cannot create, edit, delete or move any attribution rule' do
      sign_in_as_admin users(:bob)
      login_rule = rule(:author_login, 'carol', position: 1)
      trailer_rule = rule(:commit_trailer, 'claude', position: 2)

      requests = [
        -> { post settings_attribution_rules_path, params: { attribution_rule: new_rule_params } },
        -> { patch settings_attribution_rule_path(trailer_rule), params: { attribution_rule: { pattern: 'copilot' } } },
        -> { patch settings_attribution_rule_path(login_rule), params: { attribution_rule: { pattern: 'bob' } } },
        -> { delete settings_attribution_rule_path(trailer_rule) },
        -> { post move_settings_attribution_rule_path(login_rule, direction: 'down') }
      ]

      statuses = requests.map do |request|
        request.call
        response.status
      end

      assert_equal [403] * 5, statuses
      assert_equal [[1, 'carol'], [2, 'claude']], AttributionRule.ordered.pluck(:position, :pattern)
      assert_no_enqueued_jobs only: ReclassifyAttributionJob
    end

    test 'an admin who is not a steward sees the rules without any match count, and a steward sees every count' do # rubocop:disable Minitest/MultipleAssertions -- the member's page and the steward's page
      rule(:author_login, '\Acarol\z')
      rule(:commit_trailer, 'claude')
      carol_pull_requests = Array.new(2) do |index|
        PullRequest.create!(external_id: "pr-#{index}", number: index, author: 'carol', merged_at: 1.day.ago)
      end
      carol_pull_requests.first.commits.create!(sha: 'abc',
                                                message: "Fix\n\nCo-Authored-By: Claude <noreply@anthropic.com>")
      sign_in_as_admin users(:bob)

      get settings_attribution_rules_path
      member_body = response.body
      sign_in_as_steward(admin: true)
      get settings_attribution_rules_path

      assert_match 'carol', member_body
      assert_no_match 'Matches', member_body
      assert_no_match 'Add rule', member_body
      assert_no_match 'Save rule', member_body
      assert_match 'Matches 2 of', response.body
      assert_match 'Matches 1 of', response.body
    end

    test 'attribution rules answer 404 to a member' do
      sign_in_as users(:bob)

      get settings_attribution_rules_path
      index_status = response.status
      post settings_attribution_rules_path, params: { attribution_rule: new_rule_params }
      create_status = response.status

      assert_equal [404, 404], [index_status, create_status]
    end

    private

    def new_rule_params
      { matcher: 'pr_label', pattern: 'ai', attribution: 'agent' }
    end

    def rule(matcher, pattern, position: AttributionRule.next_position)
      AttributionRule.create!(matcher:, pattern:, attribution: :agent, position:)
    end
  end
end
