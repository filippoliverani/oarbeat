# frozen_string_literal: true

require 'test_helper'

module Metrics
  class IssueBouncesTest < ActiveSupport::TestCase
    test 'an issue that returns to a status it had left is bounced, one that only moves forward is not' do
      completed('OAR-1', changes: [['created', nil, 'To Do'], ['1', 'To Do', 'In Progress'],
                                   ['2', 'In Progress', 'In Review'], ['3', 'In Review', 'In Progress'],
                                   ['4', 'In Progress', 'Done']])
      completed('OAR-2', changes: [['created', nil, 'To Do'], ['5', 'To Do', 'In Progress'],
                                   ['6', 'In Progress', 'In Review'], ['7', 'In Review', 'Done']])

      result = bounces.call

      assert_equal [2, 1], [result.count, result.bounced_count]
      assert_in_delta 50.0, result.percent
    end

    test 'an issue that returns to its first status is bounced even with no creation row' do
      completed('OAR-1', changes: [['1', 'To Do', 'In Progress'], ['2', 'In Progress', 'To Do'],
                                   ['3', 'To Do', 'Done']])

      result = bounces.call

      assert_equal 1, result.bounced_count
    end

    test 'only issues completed in the range are counted' do
      completed('OAR-1', changes: [['1', 'To Do', 'In Progress'], ['2', 'In Progress', 'To Do']])
      completed('OAR-2', completed_at: Time.utc(2026, 11, 20),
                         changes: [['3', 'To Do', 'In Progress'], ['4', 'In Progress', 'To Do']])
      issue('OAR-3', completed_at: nil, changes: [['5', 'To Do', 'In Progress'], ['6', 'In Progress', 'To Do']])

      result = bounces.call

      assert_equal [1, 1], [result.count, result.bounced_count]
    end

    test 'with an attribution, only issues with a pull request of that attribution are counted' do
      completed('OAR-1', changes: [['1', 'To Do', 'In Progress'], ['2', 'In Progress', 'To Do']])
      completed('OAR-2', changes: [['3', 'To Do', 'In Progress']])
      pull_request(1, 'OAR-1', :agent)
      pull_request(2, 'OAR-2', :human)

      result = bounces(attribution: 'agent').call

      assert_equal [1, 1], [result.count, result.bounced_count]
    end

    test 'the split counts an issue under each attribution it has a pull request of' do
      completed('OAR-1', changes: [['1', 'To Do', 'In Progress'], ['2', 'In Progress', 'To Do']])
      completed('OAR-2', changes: [['3', 'To Do', 'In Progress']])
      completed('OAR-3', changes: [['4', 'To Do', 'In Progress']])
      pull_request(1, 'OAR-1', :agent)
      pull_request(2, 'OAR-1', :human)
      pull_request(3, 'OAR-2', :human)

      result = bounces.call

      assert_equal({ 'unknown' => [0, 0], 'human' => [1, 2], 'ai_assisted' => [0, 0], 'agent' => [1, 1] },
                   result.by_attribution)
    end

    test 'counts only the issues with a pull request in the filtered repository' do
      completed('OAR-1', changes: [['1', 'To Do', 'Done']])
      completed('OAR-2', changes: [['2', 'To Do', 'Done']])
      pull_request(1, 'OAR-1', :human, repository: 'acme/api')
      pull_request(2, 'OAR-2', :human, repository: 'acme/shop')

      result = bounces(repository: 'acme/api').call

      assert_equal 1, result.count
    end

    private

    def bounces(**)
      IssueBounces.new(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 13), **)
    end

    def completed(key, changes:, completed_at: Time.utc(2026, 12, 8))
      issue(key, completed_at:, changes:)
    end

    def issue(key, completed_at:, changes:)
      issue = Issue.create!(external_id: key, status: completed_at ? 'Done' : 'In Progress', completed_at:)
      changes.each_with_index do |(external_id, from_status, to_status), index|
        issue.status_changes.create!(external_id:, from_status:, to_status:,
                                     changed_at: Time.utc(2026, 11, 1) + index.hours)
      end
      issue
    end

    def pull_request(number, key, attribution, **)
      PullRequest.create!(external_id: "pr-#{number}", number:, jira_issue_key: key, attribution:, **)
    end
  end
end
