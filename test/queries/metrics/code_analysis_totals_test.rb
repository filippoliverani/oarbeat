# frozen_string_literal: true

require 'test_helper'

module Metrics
  class CodeAnalysisTotalsTest < ActiveSupport::TestCase
    setup do
      travel_to Time.utc(2026, 12, 10, 12)
      ProviderConnection.create!(provider: 'github', enabled: true, settings: { 'repo' => 'acme/shop' })
    end

    test "the totals are the latest report's in the range, with the number of reports in the range" do
      report(Time.utc(2026, 10, 28), smells: 170)
      report(Time.utc(2026, 11, 3), smells: 180)
      report(Time.utc(2026, 11, 10), smells: 184)
      report(Time.utc(2026, 11, 20), smells: 186, duplication_smells: 39, debt_minutes: 17_263,
                                     complexity: 11_543, lines: 100_638)

      result = totals.call

      assert_equal [186, 39, 17_263, 11_543, 100_638, 3],
                   [*result.latest.to_h.values_at(:smells, :duplication_smells, :debt_minutes, :complexity, :lines),
                    result.count]
      assert_equal [288, 114.7, 147],
                   [result.latest.debt_hours, result.latest.complexity_per_1000_lines, result.latest.structure_smells]
    end

    test 'a range with no report carries the totals and date of the last report before it' do
      report(Time.utc(2026, 10, 28), smells: 170)

      result = totals.call
      no_report_at_all = totals(start_date: Date.new(2026, 10, 1), end_date: Date.new(2026, 10, 27)).call

      assert_equal [170, Time.utc(2026, 10, 28), 0], [result.latest.smells, result.read_at, result.count]
      assert_nil no_report_at_all.latest
    end

    test 'each week carries the totals of the latest report up to its end, including one from before the range' do
      report(Time.utc(2026, 10, 28), smells: 170)
      report(Time.utc(2026, 11, 10), smells: 175)

      series = totals(start_date: Date.new(2026, 11, 2), end_date: Date.new(2026, 11, 15)).call.series

      assert_equal({ Date.new(2026, 11, 2) => 170, Date.new(2026, 11, 9) => 175 }, series.transform_values(&:smells))
    end

    test 'reports of another repository are left out' do
      report(Time.utc(2026, 11, 10), smells: 175, repository: 'other/repo')

      result = totals.call

      assert_equal [nil, 0], [result.latest, result.count]
    end

    test 'totals add up the latest report of each repository' do
      report_in_two_repositories

      result = totals(start_date: Date.new(2026, 11, 9), end_date: Date.new(2026, 11, 10)).call(granularity: :day)

      assert_equal [14, 2, Time.utc(2026, 11, 10)], [result.latest.smells, result.count, result.read_at]
      assert_equal({ Date.new(2026, 11, 9) => 10, Date.new(2026, 11, 10) => 14 },
                   result.series.transform_values(&:smells))
    end

    test 'totals for one repository leave the others out' do
      report_in_two_repositories

      result = totals(start_date: Date.new(2026, 11, 9), end_date: Date.new(2026, 11, 10), repository: 'acme/api')
               .call(granularity: :day)

      assert_equal 4, result.latest.smells
      assert_equal({ Date.new(2026, 11, 9) => nil, Date.new(2026, 11, 10) => 4 },
                   result.series.transform_values { it&.smells })
    end

    test 'a report with no lines of code has no complexity per 1,000 lines' do
      report(Time.utc(2026, 11, 10), smells: 0, complexity: 0, lines: 0)

      assert_nil totals.call.latest.complexity_per_1000_lines
    end

    private

    def totals(start_date: Date.new(2026, 11, 1), end_date: Date.new(2026, 11, 30), **)
      CodeAnalysisTotals.new(start_date:, end_date:, **)
    end

    def report_in_two_repositories
      ProviderConnection.for('github').update!(settings: { 'repo' => 'acme/shop, acme/api' })
      report(Time.utc(2026, 11, 9), smells: 10)
      report(Time.utc(2026, 11, 10), smells: 4, repository: 'acme/api')
    end

    def report(analyzed_at, smells:, repository: 'acme/shop', **totals)
      CodeAnalysisRun.create!(repository:, commit_sha: SecureRandom.hex(20), analyzed_at:, smells_count: smells,
                              duplication_smells_count: totals.fetch(:duplication_smells, 0),
                              debt_minutes: totals.fetch(:debt_minutes, 0), complexity: totals.fetch(:complexity, 0),
                              lines: totals.fetch(:lines, 1000))
    end
  end
end
