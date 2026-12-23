# frozen_string_literal: true

require 'test_helper'

class CodeHealthControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test class for the Code health page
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
    sign_in_as_admin
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago)
    merged_pull_request(1, loc: 40)

    get code_health_path

    assert_select '#attribution-split .notice', text: /Every PR is Unknown until you add attribution rules/
    assert_select '#attribution-split a[href=?]', '/settings/attribution_rules', text: 'Add a rule'
    assert_select '#attribution-split script', count: 0
  end

  test 'a steward who is not an admin gets no Add a rule button' do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as_steward
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago)
    merged_pull_request(1, loc: 40)

    get code_health_path

    assert_select '#attribution-split a', text: 'Add a rule', count: 0
    assert_select '#attribution-split a[href=?]', settings_attribution_rules_path, count: 0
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

  test 'the Code health page lists hotspots with a link to the pull requests touching each file' do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:alice))
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago)
    merged_pull_request(1, loc: 40).pull_request_files.create!(path: 'app/models/user.rb', additions: 30)
    merged_pull_request(2, loc: 40).pull_request_files.create!(path: 'app/models/user.rb', additions: 20)
    merged_pull_request(3, loc: 40).pull_request_files.create!(path: 'README.md', additions: 10)

    get code_health_path

    assert_select '#hotspots tbody tr:first-child td:first-child', 'app/models/user.rb'
    assert_select '#hotspots a[href=?]', '/pull_requests?path=app%2Fmodels%2Fuser.rb&range=30d&repository=acme%2Fshop',
                  text: 'See 2 PRs'
  end

  test 'Hotspots says no PRs merged in the range, not to run a backfill, when none merged' do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:alice))
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago)

    get code_health_path

    assert_select '#hotspots p', text: 'No merged PRs between Nov 10 and Dec 9.'
    assert_select '#hotspots p', text: /backfill/, count: 0
  end

  test 'Hotspots points to a GitHub backfill when PRs merged but none has file data' do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as_admin
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago)
    merged_pull_request(1, loc: 40)

    get code_health_path

    assert_select '#hotspots p', text: /No file data yet\. Run a GitHub backfill/
  end

  test 'a member told there is no file data yet gets no backfill hint ' \
       'and no link to Settings' do # rubocop:disable Minitest/MultipleAssertions -- both notes for a member, then the admin's hint
    travel_to Time.utc(2026, 12, 9, 12)
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago)
    PullRequest.create!(external_id: 'pr-1', number: 1, opened_at: Time.utc(2026, 11, 18), additions: 40,
                        deletions: 0, merged_at: Time.utc(2026, 11, 20), state: 'closed')
    sign_in_as(users(:bob))
    get code_health_path

    assert_select '#hotspots p', text: 'No file data yet.'
    assert_select '#tile-14-day-churn p', text: 'No file data for these PRs yet.'
    assert_select 'a[href^="/settings"]', count: 0

    sign_in_as_admin users(:bob)
    get code_health_path

    assert_select '#tile-14-day-churn p',
                  text: 'No file data for these PRs yet. Run the GitHub backfill in Settings to fetch it.'
  end

  test 'Hotspots says only files that are not code changed, not to run a backfill, when PRs touched nothing else' do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:alice))
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago)
    merged_pull_request(1, loc: 40).pull_request_files.create!(path: 'Gemfile.lock', additions: 40)

    get code_health_path

    assert_select '#hotspots p',
                  text: /Only files that are not code .* changed in PRs merged between Nov 10 and Dec 9\./
    assert_select '#hotspots p', text: /backfill/, count: 0
  end

  test 'Hotspots says only files that are not code changed when merged PRs touched only a spec' do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:alice))
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago)
    merged_pull_request(1, loc: 40).pull_request_files.create!(path: 'spec/models/user_spec.rb', additions: 40)

    get code_health_path

    assert_select '#hotspots p',
                  text: /Only files that are not code .* changed in PRs merged between Nov 10 and Dec 9\./
  end

  test 'Hotspots links to every file when the range touched more than the top 20, and not when it did not' do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:alice))
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago)
    pull_request = merged_pull_request(1, loc: 40)
    20.times { pull_request.pull_request_files.create!(path: "app/models/file_#{it}.rb", additions: 1) }

    get code_health_path(range: '30d')
    links_with_twenty_files = css_select('#hotspots a').count { it.text.start_with?('See all') }
    pull_request.pull_request_files.create!(path: 'app/models/file_20.rb', additions: 1)
    get code_health_path(range: '30d')

    assert_equal 0, links_with_twenty_files
    assert_select '#hotspots a[href=?]', hotspots_path(range: '30d'), text: 'See all 21 files'
  end

  test 'Hotspots shows rank, complexity, smells and rating, and says where they come from' do # rubocop:disable Minitest/MultipleAssertions -- the columns, an analyzed row, a row not analyzed, the report date and the rule
    analyzed_hotspots('app/services/checkout.rb' => [149, 3, 2075], 'app/views/home/index.html.erb' => nil)

    get code_health_path

    assert_equal(['File', 'Rank', 'Lines changed', 'PRs', 'Complexity', 'Smells', 'Rating', 'Deploys',
                  'Failed deploys'], css_select('#hotspots th').map { it.text.strip })
    assert_equal(['149', '3', 'F 2,075 minutes of technical debt'], %w[Complexity Smells Rating].map do |label|
      css_select("#hotspots tbody tr:first-child td[data-label=#{label}]").sole.text.squish
    end)
    assert_select '#hotspots tbody tr:last-child td[colspan="3"]:not([data-label])', text: 'Not analyzed'
    assert_empty(css_select('#hotspots td[data-label]').select { it.text.strip.empty? })
    assert_select '#hotspots p', text: 'Complexity, smells and rating are from the Qlty report of Dec 8.'
    assert_select '#hotspots details', text: /How files are ranked.*stylesheets.*A up to 30 minutes.*Left out/m
  end

  test 'Hotspots shows the smells and rating of a file Qlty reports smells for and no complexity' do
    analyzed_hotspots('app/javascript/chart_theme.js' => [nil, 2, 40])

    get code_health_path

    assert_equal(['None', '2', 'B 40 minutes of technical debt'], %w[Complexity Smells Rating].map do |label|
      css_select("#hotspots tbody tr td[data-label=#{label}]").sole.text.squish
    end)
  end

  test 'every rating is drawn with the same classes' do
    analyzed_hotspots('a.rb' => [10, 0, 0], 'b.rb' => [80, 2, 650])

    get code_health_path

    pill_classes = css_select('#hotspots td[data-label=Rating] span[title]').pluck('class')

    assert_equal 2, pill_classes.size
    assert_equal 1, pill_classes.uniq.size
  end

  test 'Hotspots has none of the new columns, its old intro and the bar beside Lines changed ' \
       'before any analysis report' do # rubocop:disable Minitest/MultipleAssertions -- three missing columns, the intro and the bar
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:alice))
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago,
                               settings: { 'repo' => 'acme/shop' })
    merged_pull_request(1, loc: 40).pull_request_files.create!(path: 'a.rb', additions: 30)

    get code_health_path

    assert_select '#hotspots th', text: 'Complexity', count: 0
    assert_select '#hotspots th', text: 'Rating', count: 0
    assert_select '#hotspots th', text: 'Rank', count: 0
    assert_select '#hotspots p', text: /\AFiles changed most in this range/
    assert_select '#hotspots td[data-label="Lines changed"] span[style]', count: 1
  end

  test 'the Rank bar is full width on the first hotspot and narrower on the next' do
    analyzed_hotspots('a.rb' => [10, 0, 0], 'b.rb' => [80, 2, 650])

    get code_health_path

    assert_equal ['width: 100.0%', 'width: 37.5%'],
                 css_select('#hotspots td[data-label=Rank] span[style]').pluck('style')
    assert_select '#hotspots td[data-label="Lines changed"] span[style]', count: 0
  end

  test 'the Code health page shows the latest smells, technical debt and complexity per 1,000 lines, ' \
       'each with its report count and a link to the reports' do # rubocop:disable Minitest/MultipleAssertions -- three figures, the split, the counts and the links
    connect_qlty
    4.times { analysis_report(Time.utc(2026, 11, 20 + it), smells: 180) }
    analysis_report(Time.utc(2026, 12, 8), smells: 186, duplication_smells: 39, debt_minutes: 17_263,
                                           complexity: 11_543, lines: 100_638)

    get code_health_path

    assert_equal(['186', '288 h', '114.7'], css_select('#code-analysis .figure').map { it.text.strip })
    assert_select '#tile-smells', text: /39 duplication, 147 structure\./
    assert_select '#code-analysis p', text: /Latest of 5 reports/, count: 3
    assert_select '#code-analysis a[href=?]', '/analysis_reports?range=30d', text: 'See 5 reports', count: 3
  end

  test 'the code analysis tiles ask to connect Qlty when it is not connected' do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as_admin

    get code_health_path

    connect_lines = css_select('#code-analysis p').map { it.text.squish }.grep(/\AConnect/)

    assert_equal ['Connect Qlty to see smells. Open Settings', 'Connect Qlty to see technical debt. Open Settings',
                  'Connect Qlty to see complexity per 1,000 lines. Open Settings'], connect_lines
  end

  test 'a member is told Qlty is not connected, with no link to Settings' do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:bob))

    get code_health_path

    connect_lines = css_select('#code-analysis p').map { it.text.squish }.grep(/\AConnect/)

    assert_equal ['Connect Qlty to see smells.', 'Connect Qlty to see technical debt.',
                  'Connect Qlty to see complexity per 1,000 lines.'], connect_lines
    assert_select '#code-analysis a[href^="/settings"]', count: 0
  end

  test 'a member reads the PR size threshold with no link to Settings' do
    travel_to Time.utc(2026, 12, 9, 12)
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago,
                               settings: { 'pr_size_loc_threshold' => '200' })
    [40, 120, 180, 250, 900].each_with_index { |loc, index| merged_pull_request(index + 1, loc:) }
    sign_in_as(users(:bob))
    get code_health_path

    assert_select '#tile-pr-size p', text: /Threshold \d+ lines/
    assert_select '#tile-pr-size a[href^="/settings"]', count: 0

    sign_in_as_admin users(:bob)
    get code_health_path

    assert_select '#tile-pr-size a[href^="/settings"]'
  end

  test 'the code analysis tiles show their figures in full and their charts with two reports in the range' do # rubocop:disable Minitest/MultipleAssertions -- the figures, the trend line, the charts, then a GitHub tile that keeps the rule
    connect_qlty
    analysis_report(Time.utc(2026, 12, 1), smells: 180)
    analysis_report(Time.utc(2026, 12, 8), smells: 186)
    merged_pull_request(1, loc: 40)
    merged_pull_request(2, loc: 60)

    get code_health_path

    assert_select '#code-analysis .figure.text-ink-muted', count: 0
    assert_select '#code-analysis p', text: 'Too few to trend', count: 0
    assert_select '#code-analysis div[id^="chart-"]', count: 3
    assert_select '#tile-pr-size p', text: 'Too few to trend'
  end

  test 'the code analysis tiles show the last report\'s figures and date when the range has none' do
    connect_qlty
    analysis_report(Time.utc(2026, 10, 30), smells: 170)

    get code_health_path(range: '7d')

    assert_select '#tile-smells .figure', '170'
    assert_select '#tile-smells p', text: /From the report on Oct 30; none in this range/
    assert_select '#code-analysis a', text: /See 0 reports/, count: 0
  end

  test 'the code analysis tiles say they are not filtered when an attribution filter is on, ' \
       'and their links drop the filter' do
    connect_qlty
    analysis_report(Time.utc(2026, 12, 8), smells: 186)

    get code_health_path(attribution: 'agent')

    assert_select '#code-analysis p', text: 'Not filtered by attribution: Qlty measures the whole codebase.', count: 3
    assert_select '#code-analysis a[href=?]', '/analysis_reports?range=30d', count: 3
  end

  test 'each code analysis tile states its change from the previous period in its own unit' do
    connect_qlty
    analysis_report(Time.utc(2026, 10, 20), smells: 182, debt_minutes: 16_980, complexity: 11_410, lines: 100_000)
    analysis_report(Time.utc(2026, 12, 8), smells: 186, debt_minutes: 17_263, complexity: 11_543, lines: 100_638)

    get code_health_path

    assert_equal ['Up 4 on prior 30 days', 'Up 5 h on prior 30 days', 'Up 0.6 on prior 30 days'],
                 css_select('#code-analysis p').map(&:text).grep(/on prior/)
  end

  test 'the Smells tile links to the listed smells of the latest report, ' \
       'and has no such link when the report lists none' do
    connect_qlty
    run = analysis_report(Time.utc(2026, 12, 8), smells: 3)
    get code_health_path
    links_with_no_list = css_select('#tile-smells a[href^="/smells"]').size

    list_smells(run, 'app/models/user.rb', count: 3)
    get code_health_path

    assert_equal 0, links_with_no_list
    assert_select '#tile-smells a[href=?]', '/smells?range=30d', text: 'See 3 smells from the latest report'
  end

  test "a hotspot's smell count links to that file's smells when its repository's report lists them" do
    analyzed_hotspots('app/services/checkout.rb' => [149, 3, 2075])
    get code_health_path
    links_with_no_list = css_select('#hotspots td[data-label=Smells] a').size

    list_smells(CodeAnalysisRun.sole, 'app/services/checkout.rb', count: 3)
    get code_health_path

    assert_equal 0, links_with_no_list
    assert_select '#hotspots td[data-label=Smells] a[href=?]',
                  '/smells?path=app%2Fservices%2Fcheckout.rb&range=30d&repository=acme%2Fshop', text: '3'
  end

  private

  def connect_qlty
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:alice))
    ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 5.minutes.ago,
                               settings: { 'repo' => 'acme/shop' })
    ProviderConnection.create!(provider: 'qlty', enabled: true, last_synced_at: 1.day.ago)
  end

  def analysis_report(analyzed_at, smells:, **totals)
    CodeAnalysisRun.create!(repository: 'acme/shop', commit_sha: SecureRandom.hex(20), analyzed_at:,
                            smells_count: smells, duplication_smells_count: totals.fetch(:duplication_smells, 0),
                            debt_minutes: totals.fetch(:debt_minutes, 0), complexity: totals.fetch(:complexity, 0),
                            lines: totals.fetch(:lines, 1000))
  end

  def list_smells(run, path, count:)
    count.times do
      CodeSmell.create!(code_analysis_run: run, path:, start_line: 1, end_line: 9, rule: 'function-complexity',
                        category: 'structure', debt_minutes: 5, message: 'Function with high complexity')
    end
  end

  def analyzed_hotspots(files)
    connect_qlty
    analysis_report(Time.utc(2026, 12, 8, 10), smells: 0)
    pull_request = merged_pull_request(1, loc: 400)
    files.zip([300, 100]) do |(path, analysis), additions|
      pull_request.pull_request_files.create!(path:, additions:)
      complexity, smells, debt_minutes = analysis
      AnalyzedFile.create!(repository: 'acme/shop', path:, complexity:, smells:, debt_minutes:) if analysis
    end
  end

  def merged_pull_request(number, loc:)
    PullRequest.create!(external_id: "pr-#{number}", number:, repository: 'acme/shop',
                        opened_at: Time.utc(2026, 12, 1), additions: loc, deletions: 0,
                        merged_at: Time.utc(2026, 12, 2), state: 'closed')
  end
end
