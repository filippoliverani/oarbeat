# frozen_string_literal: true

require 'test_helper'

class CodeSmellsControllerTest < ActionDispatch::IntegrationTest
  COMMIT = '2' * 40
  LABELS = ['Kind', 'Rule', 'Message', 'Technical debt'].freeze

  setup do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:alice))
    ProviderConnection.create!(provider: 'github', enabled: true, settings: { 'repo' => 'acme/shop' })
  end

  test 'the smells list shows each smell of the latest report with its message, most technical debt first, ' \
       'and links its lines to GitHub at the report\'s commit' do # rubocop:disable Minitest/MultipleAssertions -- the rows in order, then the link of each
    run = analysis_report('acme/shop')
    smell(run, 'lib/a b#c.rb', 3..9, rule: 'function-complexity', debt_minutes: 25,
                                     message: 'Function with high complexity (count = 42): call')
    smell(run, 'app/services/checkout.rb', 40..71, rule: 'similar-code', category: 'duplication', debt_minutes: 95,
                                                   message: 'Found 32 lines of similar code in 2 locations (mass = 68)')
    smell(run, 'app/models/user.rb', 12..12, rule: 'function-parameters', debt_minutes: 17,
                                             message: 'Function with many parameters (count = 7): register')
    smell(analysis_report('other/repo'), 'lib/untracked.rb', 1..2)

    get code_smells_path

    assert_equal [
      ['Duplication', 'Similar code', 'Found 32 lines of similar code in 2 locations (mass = 68)', '1 h 35 min'],
      ['Structure', 'Function complexity', 'Function with high complexity (count = 42): call', '25 min'],
      ['Structure', 'Function parameters', 'Function with many parameters (count = 7): register', '17 min']
    ], listed_rows
    blob = "https://github.com/acme/shop/blob/#{COMMIT}"

    assert_select '#smells a[href=?]', "#{blob}/app/services/checkout.rb#L40-L71", text: '40 to 71'
    assert_select '#smells a[href=?]', "#{blob}/lib/a%20b%23c.rb#L3-L9", text: '3 to 9'
    assert_select '#smells a[href=?]', "#{blob}/app/models/user.rb#L12-L12", text: '12'
  end

  test 'the smells list for one file shows only that file\'s smells' do
    run = analysis_report('acme/shop')
    smell(run, 'app/models/user.rb', 12..12)
    smell(run, 'app/services/checkout.rb', 40..71)

    get code_smells_path(repository: 'acme/shop', path: 'app/models/user.rb')

    assert_equal ['app/models/user.rb'], listed_files
    assert_select '#smells a', text: 'See every smell'
  end

  test 'with no listed smells the page says so and shows no table' do
    analysis_report('acme/shop', smells: 4)

    get code_smells_path

    assert_select '#smells p', text: 'No smells are listed. Oarbeat lists the smells of the latest analysis report ' \
                                     "when CI sends Qlty's own files."
    assert_select 'table', count: 0
  end

  test 'with several repositories the smells list offers a Repository filter and no other, ' \
       'and shows the chosen repository\'s smells' do # rubocop:disable Minitest/MultipleAssertions -- the list, the select, the carried range and the two controls left out
    ProviderConnection.for('github').update!(settings: { 'repo' => 'acme/shop, acme/api' })
    smell(analysis_report('acme/shop'), 'app/models/user.rb', 12..12)
    smell(analysis_report('acme/api'), 'lib/api.rb', 1..2)

    get code_smells_path(range: '90d', repository: 'acme/api')

    assert_equal ['api:lib/api.rb'], listed_files
    assert_select 'select[name=repository] option[selected][value=?]', 'acme/api'
    assert_select 'input[type=hidden][name=range][value=?]', '90d'
    assert_select 'input[type=radio][name=range]', 0
    assert_select 'select[name=attribution]', 0
  end

  private

  def analysis_report(repository, smells: 1)
    CodeAnalysisRun.create!(repository:, commit_sha: COMMIT, analyzed_at: Time.utc(2026, 12, 8), smells_count: smells,
                            duplication_smells_count: 0, debt_minutes: 0, complexity: 0, lines: 1000)
  end

  def smell(run, path, lines, rule: 'function-complexity', category: 'structure', debt_minutes: 5, message: 'A smell') # rubocop:disable Metrics/ParameterLists -- one keyword per column a test sets
    CodeSmell.create!(code_analysis_run: run, path:, start_line: lines.begin, end_line: lines.end, rule:, category:,
                      debt_minutes:, message:)
  end

  def listed_rows
    css_select('#smells tbody tr').map do |row|
      LABELS.map { row.at_css("td[data-label='#{it}']").text.strip }
    end
  end

  def listed_files
    css_select('#smells tbody tr td:first-child').map { it.text.strip }
  end
end
