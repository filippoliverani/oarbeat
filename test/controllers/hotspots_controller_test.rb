# frozen_string_literal: true

require 'test_helper'

class HotspotsControllerTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:alice))
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago)
  end

  test 'the hotspots list shows 50 files a page, most lines changed first, and its second page shows the rest ' \
       'with the same range' do # rubocop:disable Minitest/MultipleAssertions -- both pages, the count line and the range kept by the pager
    merged_with_files(51)

    get hotspots_path(range: '30d')
    first_page = [listed_paths.size, listed_paths.first]
    get hotspots_path(range: '30d', page: 2)

    assert_equal [50, 'app/models/file_51.rb'], first_page
    assert_equal ['app/models/file_1.rb'], listed_paths
    assert_select '#hotspots p', text: '51 files, from 1 PR'
    assert_select '#hotspots a[rel=prev][href*="range=30d"]'
  end

  test 'a page number past the end does not answer 500' do
    merged_with_files(1)

    get hotspots_path(page: 99)

    assert_response :success
  end

  private

  def listed_paths
    css_select('#hotspots tbody tr td:first-child').map { it.text.strip }
  end

  def merged_with_files(count)
    pull_request = PullRequest.create!(external_id: 'pr-1', number: 1, opened_at: Time.utc(2026, 12, 1),
                                       merged_at: Time.utc(2026, 12, 2), state: 'closed')
    (1..count).each do |index|
      pull_request.pull_request_files.create!(path: "app/models/file_#{index}.rb", additions: index, deletions: 0)
    end
  end
end
