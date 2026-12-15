# frozen_string_literal: true

require 'test_helper'

class CodeAnalysisRunsControllerTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:alice))
    ProviderConnection.create!(provider: 'github', enabled: true, settings: { 'repo' => 'acme/shop' })
  end

  test 'the reports list shows each report in the range with its smells, its change from the report before, ' \
       'its technical debt and complexity, and the pull request it analyzed' do # rubocop:disable Minitest/MultipleAssertions -- the changes in order, one row's figures, its PR link and its commit link
    analysis_report('1' * 40, Time.utc(2026, 11, 1), smells: 184)
    analysis_report('2' * 40, Time.utc(2026, 11, 20), smells: 186, duplication_smells: 39, debt_minutes: 17_263,
                                                      complexity: 11_543, lines: 100_638)
    analysis_report('3' * 40, Time.utc(2026, 12, 1), smells: 185)
    PullRequest.create!(external_id: 'pr-12', number: 12, title: 'Split checkout', opened_at: Time.utc(2026, 11, 18),
                        merged_at: Time.utc(2026, 11, 20), merge_commit_sha: '2' * 40, state: 'closed')

    get code_analysis_runs_path

    assert_equal(['Down 1', 'Up 2'], css_select('#analysis-reports td[data-label=Change]').map { it.text.strip })
    figures = ['Duplication', 'Technical debt', 'Complexity per 1,000 lines'].map do |label|
      css_select("#analysis-reports tbody tr:last-child td[data-label='#{label}']").sole.text.strip
    end

    assert_equal ['39', '287 h 43 min', '114.7'], figures
    assert_select '#analysis-reports a[href=?]', 'https://github.com/acme/shop/pull/12', text: '#12 Split checkout'
    assert_select '#analysis-reports a[href=?]', "https://github.com/acme/shop/commit/#{'2' * 40}", text: '2222222'
  end

  test 'analysis reports sorted by complexity put a report with no lines last in both directions' do
    analysis_report('1' * 40, Time.utc(2026, 12, 1), smells: 1, complexity: 100, lines: 1000)
    analysis_report('2' * 40, Time.utc(2026, 12, 2), smells: 1, complexity: 50, lines: 0)
    analysis_report('3' * 40, Time.utc(2026, 12, 3), smells: 1, complexity: 300, lines: 1000)

    orders = %w[desc asc].map do |dir|
      get code_analysis_runs_path(sort: 'complexity', dir:)
      listed_commits
    end

    assert_equal [%w[3333333 1111111 2222222], %w[1111111 3333333 2222222]], orders
  end

  test 'analysis reports sorted by change list the largest increase first and the first report last' do
    analysis_report('1' * 40, Time.utc(2026, 12, 1), smells: 100)
    analysis_report('2' * 40, Time.utc(2026, 12, 2), smells: 102)
    analysis_report('3' * 40, Time.utc(2026, 12, 3), smells: 110)
    analysis_report('4' * 40, Time.utc(2026, 12, 4), smells: 105)

    get code_analysis_runs_path(sort: 'change')

    assert_equal %w[3333333 2222222 4444444 1111111], listed_commits
  end

  test 'the reports list says there are no reports in a range without any' do
    get code_analysis_runs_path

    assert_select '#analysis-reports p', text: 'No analysis reports between Nov 10 and Dec 9.'
    assert_select '#analysis-reports table', count: 0
  end

  private

  def listed_commits
    css_select('#analysis-reports td[data-label=Commit] a').map { it.text.strip }
  end

  def analysis_report(commit_sha, analyzed_at, smells:, **totals)
    CodeAnalysisRun.create!(repository: 'acme/shop', commit_sha:, analyzed_at:, smells_count: smells,
                            duplication_smells_count: totals.fetch(:duplication_smells, 0),
                            debt_minutes: totals.fetch(:debt_minutes, 0), complexity: totals.fetch(:complexity, 0),
                            lines: totals.fetch(:lines, 1000))
  end
end
