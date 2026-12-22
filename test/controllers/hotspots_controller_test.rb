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
    assert_select '#hotspots h2', text: '51 files'
    assert_select '#hotspots p', text: 'From 1 PR'
    assert_select '#hotspots a[rel=prev][href*="range=30d"]'
    assert_select '#hotspots p', text: '51 to 51 of 51'
  end

  test 'a page past the last one sends the reader to the last page with the same range' do
    merged_with_files(51)

    get hotspots_path(range: '30d', page: 9)

    assert_redirected_to hotspots_path(range: '30d', page: 2)
  end

  test 'a later page shows each file at its place in the range, with a bar measured against the top file' do
    analyzed_files(51)

    get hotspots_path(range: '30d', page: 2)

    rank = css_select('#hotspots td[data-label=Rank]').sole

    assert_equal ['51', 'width: 2.0%'], [rank.text.strip, rank.at_css('span[style]')['style']]
  end

  test 'the hotspots list sorted by lines changed, fewest first, shows each file at its rank' do
    analyzed_files(3)

    get hotspots_path(range: '30d', sort: 'lines_changed', dir: 'asc')

    assert_equal %w[app/models/file_1.rb app/models/file_2.rb app/models/file_3.rb], listed_paths
    assert_equal(%w[3 2 1], css_select('#hotspots td[data-label=Rank]').map { it.text.strip })
    assert_select 'form input[type=hidden][name=sort][value=lines_changed]'
  end

  test 'a page past the last one keeps the sort on the way back' do
    merged_with_files(51)

    get hotspots_path(range: '30d', sort: 'deploys', dir: 'asc', page: 9)

    assert_redirected_to hotspots_path(range: '30d', sort: 'deploys', dir: 'asc', page: 2)
  end

  test 'the hotspots list marks Rank as the current sort, highest first, and Code health has no sort links' do
    analyzed_files(2)

    get hotspots_path(range: '30d')
    current = css_select('#hotspots th[aria-sort]').map { [it.text.strip, it['aria-sort']] }
    failed_deploys = URI(css_select('#hotspots th a').find { it.text == 'Failed deploys' }['href']).query
    get code_health_path(range: '30d')

    assert_equal [[%w[Rank descending]], %w[failed_deploys desc]],
                 [current, Rack::Utils.parse_query(failed_deploys).values_at('sort', 'dir')]
    assert_select '#hotspots th a', 0
  end

  test 'the hotspots sort menu reads Rank, highest first by default' do
    analyzed_files(2)

    get hotspots_path(range: '30d')

    assert_select '#hotspots details summary', 'Sorted by Rank, highest first'
  end

  test 'the hotspots list marks Code health as the page it belongs to' do
    get hotspots_path

    assert_select 'a[aria-current=page]', text: 'Code health'
  end

  private

  def analyzed_files(count)
    ProviderConnection.find_by!(provider: 'github').update!(settings: { 'repo' => 'acme/shop' })
    CodeAnalysisRun.create!(repository: 'acme/shop', commit_sha: 'a' * 40, analyzed_at: Time.utc(2026, 12, 8),
                            smells_count: 0, duplication_smells_count: 0, debt_minutes: 0, complexity: 0, lines: 1000)
    merged_with_files(count)
    (1..count).each do |index|
      AnalyzedFile.create!(repository: 'acme/shop', path: "app/models/file_#{index}.rb", complexity: 1, smells: 0,
                           debt_minutes: 0)
    end
  end

  def listed_paths
    css_select('#hotspots tbody tr td:first-child').map { it.text.strip }
  end

  def merged_with_files(count)
    pull_request = PullRequest.create!(external_id: 'pr-1', number: 1, repository: 'acme/shop',
                                       opened_at: Time.utc(2026, 12, 1), merged_at: Time.utc(2026, 12, 2),
                                       state: 'closed')
    (1..count).each do |index|
      pull_request.pull_request_files.create!(path: "app/models/file_#{index}.rb", additions: index, deletions: 0)
    end
  end
end
