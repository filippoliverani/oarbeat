# frozen_string_literal: true

require 'test_helper'

module Metrics
  class CycleTimeBreakdownTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength -- one test per stage rule
    test 'reports the median of each stage for a fully linked issue, pull request and deployment' do
      # coding 4 h, pickup 2 h, review 6 h, deploy 4 h
      issue(1, started_at: Time.utc(2026, 12, 1, 8))
      pull_request(1, opened_at: Time.utc(2026, 12, 1, 12), first_reviewed_at: Time.utc(2026, 12, 1, 14),
                      merged_at: Time.utc(2026, 12, 1, 20), deployed_at: Time.utc(2026, 12, 2, 0))
      # coding 10 h, pickup 1 h, review 2 h, deploy 2 h
      issue(2, started_at: Time.utc(2026, 12, 2, 0))
      pull_request(2, opened_at: Time.utc(2026, 12, 2, 10), first_reviewed_at: Time.utc(2026, 12, 2, 11),
                      merged_at: Time.utc(2026, 12, 2, 13), deployed_at: Time.utc(2026, 12, 2, 15))

      result = breakdown.call

      assert_equal [7.0, 1.5, 4.0, 3.0], stage_medians(result)
      assert_equal 2, result.count
      assert_equal({ 'coding' => 2, 'pickup' => 2, 'review' => 2, 'deploy' => 2 }, result.stage_counts)
    end

    test 'a pull request with no Jira issue still contributes to pickup, review and deploy' do
      pull_request(1, opened_at: Time.utc(2026, 12, 1, 12), first_reviewed_at: Time.utc(2026, 12, 1, 14),
                      merged_at: Time.utc(2026, 12, 1, 20), deployed_at: Time.utc(2026, 12, 2, 0))

      result = breakdown.call

      assert_equal [nil, 2.0, 6.0, 4.0], stage_medians(result)
      assert_equal 0, result.stage_counts['coding']
    end

    test 'an undeployed pull request is left out of the deploy stage only' do
      issue(1, started_at: Time.utc(2026, 12, 1, 8))
      pull_request(1, opened_at: Time.utc(2026, 12, 1, 12),
                      first_reviewed_at: Time.utc(2026, 12, 1, 14), merged_at: Time.utc(2026, 12, 1, 20))

      result = breakdown.call

      assert_equal [4.0, 2.0, 6.0, nil], stage_medians(result)
    end

    test 'a pull request with no Jira issue counts coding time from its first commit' do
      pull_request(1, first_commit_at: Time.utc(2026, 12, 1, 9), opened_at: Time.utc(2026, 12, 1, 12),
                      merged_at: Time.utc(2026, 12, 1, 20))

      result = breakdown.call

      assert_equal [3.0, 1], [result.coding_hours, result.stage_counts['coding']]
    end

    test 'a pull request opened before its issue started counts coding time from its first commit' do
      issue(1, started_at: Time.utc(2026, 12, 1, 12))
      pull_request(1, first_commit_at: Time.utc(2026, 12, 1, 3), opened_at: Time.utc(2026, 12, 1, 8),
                      merged_at: Time.utc(2026, 12, 1, 20))

      result = breakdown.call

      assert_in_delta 5.0, result.coding_hours
    end

    test 'a pull request whose issue started before its first commit counts coding time from the issue' do
      issue(1, started_at: Time.utc(2026, 12, 1, 2))
      pull_request(1, first_commit_at: Time.utc(2026, 12, 1, 6), opened_at: Time.utc(2026, 12, 1, 8),
                      merged_at: Time.utc(2026, 12, 1, 20))

      result = breakdown.call

      assert_in_delta 6.0, result.coding_hours
    end

    test 'a pull request opened before its issue started, with no commit stored, counts zero coding time' do
      issue(1, started_at: Time.utc(2026, 12, 1, 12))
      pull_request(1, opened_at: Time.utc(2026, 12, 1, 8),
                      merged_at: Time.utc(2026, 12, 1, 20))

      result = breakdown.call

      assert_in_delta 0.0, result.coding_hours
    end

    test 'names the stage with the largest median as slowest' do
      issue(1, started_at: Time.utc(2026, 12, 1, 8))
      pull_request(1, opened_at: Time.utc(2026, 12, 1, 9),
                      first_reviewed_at: Time.utc(2026, 12, 1, 10), merged_at: Time.utc(2026, 12, 2, 10),
                      deployed_at: Time.utc(2026, 12, 2, 12))

      result = breakdown.call

      assert_equal 'review', result.slowest_stage
    end

    test 'reports each stage\'s median per week and nil for a week with no pull request in that stage' do
      pull_request(1, opened_at: Time.utc(2026, 12, 1, 8), first_reviewed_at: Time.utc(2026, 12, 1, 10),
                      merged_at: Time.utc(2026, 12, 1, 14), deployed_at: Time.utc(2026, 12, 1, 16))
      pull_request(2, opened_at: Time.utc(2026, 12, 8, 8), first_reviewed_at: Time.utc(2026, 12, 8, 10),
                      merged_at: Time.utc(2026, 12, 8, 20))

      result = breakdown.call

      assert_equal({ Date.new(2026, 11, 30) => 4.0, Date.new(2026, 12, 7) => 10.0 }, result.series['review'])
      assert_equal({ Date.new(2026, 11, 30) => 2.0, Date.new(2026, 12, 7) => nil }, result.series['deploy'])
    end

    test 'applies the attribution filter' do
      pull_request(1, opened_at: Time.utc(2026, 12, 1, 8), first_reviewed_at: Time.utc(2026, 12, 1, 10),
                      merged_at: Time.utc(2026, 12, 1, 14), attribution: :human)
      pull_request(2, opened_at: Time.utc(2026, 12, 1, 8), first_reviewed_at: Time.utc(2026, 12, 1, 18),
                      merged_at: Time.utc(2026, 12, 1, 20), attribution: :agent)

      result = breakdown(attribution: 'agent').call

      assert_equal 1, result.count
      assert_in_delta 10.0, result.pickup_hours
    end

    test 'with an author, coding time counts only pull requests whose issue is assigned to a Jira account ' \
         'matched to that author' do
      JiraIdentity.create!(account_id: 'acc-alice', github_login: 'alice')
      JiraIdentity.create!(account_id: 'acc-bob', github_login: 'bob')
      issue(1, started_at: Time.utc(2026, 12, 1, 0), assignee_account_id: 'acc-alice')
      pull_request(1, opened_at: Time.utc(2026, 12, 1, 6), merged_at: Time.utc(2026, 12, 1, 20), author: 'alice')
      issue(2, started_at: Time.utc(2026, 12, 1, 0), assignee_account_id: 'acc-bob')
      pull_request(2, opened_at: Time.utc(2026, 12, 1, 20), merged_at: Time.utc(2026, 12, 1, 22), author: 'alice')

      alice = breakdown(author: 'alice').call
      team = breakdown.call

      assert_equal [6.0, 1], [alice.coding_hours, alice.stage_counts['coding']]
      assert_in_delta 13.0, team.coding_hours
    end

    test 'with an author whose Jira account is not matched, coding time is nil and the other three stages ' \
         'are reported' do
      issue(1, started_at: Time.utc(2026, 12, 1, 0), assignee_account_id: 'acc-alice')
      pull_request(1, opened_at: Time.utc(2026, 12, 1, 6), first_reviewed_at: Time.utc(2026, 12, 1, 8),
                      merged_at: Time.utc(2026, 12, 1, 12), deployed_at: Time.utc(2026, 12, 1, 13), author: 'alice')

      result = breakdown(author: 'alice').call

      assert_equal [nil, 2.0, 4.0, 1.0], stage_medians(result)
    end

    test 'with an author, an issue assigned to someone else is ignored and coding time starts at the first commit' do
      JiraIdentity.create!(account_id: 'acc-bob', github_login: 'bob')
      issue(1, started_at: Time.utc(2026, 12, 1, 0), assignee_account_id: 'acc-bob')
      pull_request(1, first_commit_at: Time.utc(2026, 12, 1, 4), opened_at: Time.utc(2026, 12, 1, 6),
                      merged_at: Time.utc(2026, 12, 1, 20), author: 'alice')

      alice = breakdown(author: 'alice').call
      team = breakdown.call

      assert_equal [2.0, 6.0], [alice.coding_hours, team.coding_hours]
    end

    private

    def breakdown(**scope)
      CycleTimeBreakdown.new(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 13), **scope)
    end

    def stage_medians(result)
      [result.coding_hours, result.pickup_hours, result.review_hours, result.deploy_hours].map { it&.round(6) }
    end

    def issue(number, started_at:, assignee_account_id: nil)
      Issue.create!(external_id: "OAR-#{number}", started_at:, assignee_account_id:)
    end

    def pull_request(number, deployed_at: nil, **attributes)
      ship("merge-#{number}", deployed_at) if deployed_at
      PullRequest.create!(external_id: "pr-#{number}", number:, merge_commit_sha: "merge-#{number}",
                          jira_issue_key: "OAR-#{number}", **attributes)
    end

    def ship(sha, deployed_at)
      deployment = Deployment.create!(external_id: "rel-#{sha}", deployed_at:, status: 'succeeded')
      Commit.create!(sha:, deployment:)
    end
  end
end
