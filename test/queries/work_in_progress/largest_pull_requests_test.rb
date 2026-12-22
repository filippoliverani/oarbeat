# frozen_string_literal: true

require 'test_helper'

class WorkInProgress
  class LargestPullRequestsTest < ActiveSupport::TestCase
    setup do
      travel_to Time.utc(2026, 12, 9, 12)
      ProviderConnection.create!(provider: 'jira', enabled: true, settings: { 'project_key' => 'OAR' })
    end

    test 'lists the open PRs with the most lines changed, largest first, at most five' do
      (1..7).each { pull_request(it, loc: it * 10) }

      assert_equal([7, 6, 5, 4, 3], largest.map { it.pull_request.number })
    end

    test 'leaves out merged PRs and bot PRs' do
      Issue.create!(external_id: 'OAR-1', title: 'Issue OAR-1', status: 'In Progress')
      pull_request(1, loc: 500, author: 'dependabot[bot]', jira_issue_key: 'OAR-1')
      pull_request(2, loc: 900, state: 'merged', merged_at: 1.day.ago, jira_issue_key: 'OAR-1')
      pull_request(3, loc: 40)

      assert_equal([3], largest.map { it.pull_request.number })
    end

    test 'counts the hotspot files a PR changes, and has no count for a PR with no stored files' do
      with_files(pull_request(1, loc: 300), 'app/a.rb', 'app/c.rb')
      pull_request(2, loc: 200)
      with_files(pull_request(3, loc: 100), 'app/c.rb')

      hotspot_files = [[nil, 'app/a.rb'], [nil, 'app/b.rb']]
      counts = largest(hotspot_files:).to_h { [it.pull_request.number, it.hotspot_count] }

      assert_equal({ 1 => 1, 2 => nil, 3 => 0 }, counts)
    end

    private

    def largest(hotspot_files: [])
      work = WorkInProgress.new(stale_after: 5.days).call
      LargestPullRequests.new(work.issues.flat_map(&:pull_requests) + work.other_pull_requests, hotspot_files:).call
    end

    def pull_request(number, loc:, state: 'open', author: 'alice', **)
      PullRequest.create!(external_id: "pr-#{number}", number:, title: "PR #{number}", author:, state:,
                          opened_at: 5.days.ago, additions: loc, deletions: 0, **)
    end

    def with_files(pull_request, *paths)
      paths.each { pull_request.pull_request_files.create!(path: it, additions: 1, deletions: 0) }
    end
  end
end
