# frozen_string_literal: true

require 'test_helper'

class PullRequestTest < ActiveSupport::TestCase
  test "with a project key, a branch that starts with another key-shaped word yields the project's key" do
    key = PullRequest.extract_jira_issue_key('fix-123-OAR-42-retry-webhooks', 'Retry webhooks', project_key: 'oar')

    assert_equal 'OAR-42', key
  end

  test 'with a project key, a branch and title with no key of the project yield no key' do
    key = PullRequest.extract_jira_issue_key('bump-rails-8', 'Bump RAILS-8.1', project_key: 'OAR')

    assert_nil key
  end
end
