# frozen_string_literal: true

require 'test_helper'

class IssuesControllerTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.utc(2026, 12, 9, 12)
    ProviderConnection.create!(provider: 'jira', enabled: true,
                               settings: { 'project_key' => 'OAR', 'site_url' => 'https://acme.atlassian.net' })
  end

  test 'the issues list shows issues completed in the range, latest first' do
    sign_in_as(users(:bob))
    issue('OAR-1', completed_at: Time.utc(2026, 12, 2, 10))
    issue('OAR-2', completed_at: Time.utc(2026, 12, 5, 10))
    issue('OAR-3', completed_at: nil)
    issue('OAR-4', completed_at: Time.utc(2026, 10, 1, 10))

    get issues_path(range: '30d')

    assert_equal %w[OAR-2 OAR-1], listed_keys
    assert_select '#issues a[href=?]', 'https://acme.atlassian.net/browse/OAR-2'
  end

  test 'filtered to bounced it lists only bounced issues, each with the statuses it moved between' do
    sign_in_as(users(:bob))
    bounced = issue('OAR-1', completed_at: Time.utc(2026, 12, 5, 10))
    status_change(bounced, '1', 'To Do', 'In Progress', Time.utc(2026, 12, 2, 9))
    status_change(bounced, '2', 'In Progress', 'In Review', Time.utc(2026, 12, 3, 9))
    status_change(bounced, '3', 'In Review', 'In Progress', Time.utc(2026, 12, 3, 15))
    status_change(bounced, '4', 'In Progress', 'Done', Time.utc(2026, 12, 5, 10))
    forward = issue('OAR-2', completed_at: Time.utc(2026, 12, 6, 10))
    status_change(forward, '5', 'To Do', 'Done', Time.utc(2026, 12, 6, 10))

    get issues_path(range: '30d', bounced: true)

    assert_equal %w[OAR-1], listed_keys
    assert_select '#issues td[data-label=Bounces]', text: 'In Review to In Progress, Dec 3'
  end

  test 'the issues list requires authentication' do
    get issues_path

    assert_redirected_to new_session_url
  end

  private

  def listed_keys
    css_select('#issues tbody tr td:first-child').map { it.text[/OAR-\d+/] }
  end

  def issue(key, completed_at:)
    Issue.create!(external_id: key, title: "Issue #{key}", issue_type: 'Story', status: completed_at ? 'Done' : 'To Do',
                  assignee: 'Alice Example', completed_at:)
  end

  def status_change(issue, external_id, from_status, to_status, changed_at)
    issue.status_changes.create!(external_id:, from_status:, to_status:, changed_at:)
  end
end
