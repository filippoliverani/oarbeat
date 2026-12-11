# frozen_string_literal: true

require 'test_helper'

module Settings
  class JiraIdentitiesControllerTest < ActionDispatch::IntegrationTest
    setup do
      PullRequest.create!(external_id: 'pr-1', number: 1, author: 'alice')
      @identity = JiraIdentity.create!(account_id: 'acc-alice', display_name: 'Alice Example')
    end

    test 'saving a GitHub login for a Jira account stores it, and choosing Not matched clears it' do
      sign_in_as_steward(admin: true)

      patch settings_jira_identity_path(@identity), params: { jira_identity: { github_login: 'alice' } }
      matched = @identity.reload.github_login
      patch settings_jira_identity_path(@identity), params: { jira_identity: { github_login: '' } }

      assert_redirected_to settings_jira_identities_path
      assert_equal ['alice', nil], [matched, @identity.reload.github_login]
    end

    test 'a login that is not a known author is rejected with the error shown' do
      sign_in_as_steward(admin: true)

      patch settings_jira_identity_path(@identity), params: { jira_identity: { github_login: 'mallory' } }

      assert_response :unprocessable_content
      assert_select "#jira_identity_#{@identity.id}_github_login_error", text: 'Pick a login from the list'
      assert_nil @identity.reload.github_login
    end

    test 'Jira accounts require authentication' do
      get settings_jira_identities_path

      assert_redirected_to new_session_url
    end

    test 'the Jira accounts page answers 404 to an admin who is not a steward, and Settings does not link to it' do # rubocop:disable Minitest/MultipleAssertions -- the page, the write and the Settings link
      sign_in_as_admin users(:bob)

      get settings_jira_identities_path
      page_status = response.status
      patch settings_jira_identity_path(@identity), params: { jira_identity: { github_login: 'alice' } }
      write_status = response.status
      get settings_provider_connections_path

      assert_equal [404, 404], [page_status, write_status]
      assert_nil @identity.reload.github_login
      assert_select 'a[href=?]', settings_jira_identities_path, count: 0
      assert_select 'a[href=?]', settings_attribution_rules_path
    end
  end
end
