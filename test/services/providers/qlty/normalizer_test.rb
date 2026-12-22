# frozen_string_literal: true

require 'test_helper'

module Providers
  module Qlty
    class NormalizerTest < ActiveSupport::TestCase
      FIXTURE_FILES = [
        ['app/javascript/cart.js', 9, 0, 0, 75],
        ['app/models/user.rb', 22, 1, 17, 180],
        ['app/services/checkout.rb', 149, 3, 2075, 620]
      ].freeze

      setup do
        ProviderConnection.create!(provider: 'github', enabled: true, settings: { 'repo' => 'acme/shop' })
        ProviderConnection.create!(provider: 'qlty', enabled: true)
      end

      test 'a report stores its run with the totals of its files, and one analyzed file per reported file' do
        normalize report

        assert_equal ['acme/shop', 3, 4, 1, 2092, 180, 875],
                     CodeAnalysisRun.sole.values_at(:repository, :files_count, :smells_count, :duplication_smells_count,
                                                    :debt_minutes, :complexity, :lines)
        assert_equal FIXTURE_FILES, analyzed_files
      end

      test 'a newer report replaces the analyzed files and drops the ones it no longer lists' do
        normalize report

        normalize newer_report_without_cart

        assert_equal %w[app/models/user.rb app/services/checkout.rb], AnalyzedFile.order(:path).pluck(:path)
      end

      test 'an older report processed after a newer one records its run and leaves the analyzed files alone' do
        normalize newer_report_without_cart

        normalize report

        assert_equal 2, CodeAnalysisRun.count
        assert_equal %w[app/models/user.rb app/services/checkout.rb], AnalyzedFile.order(:path).pluck(:path)
      end

      test 'the same report normalized twice leaves one run and the same analyzed files' do
        2.times { normalize report }

        assert_equal 1, CodeAnalysisRun.count
        assert_equal FIXTURE_FILES, analyzed_files
      end

      test 'a report for another branch is ignored' do
        normalize report('branch' => 'feature/x')

        assert_equal [0, 0], [CodeAnalysisRun.count, AnalyzedFile.count]
      end

      test 'a report for a repository other than the tracked one is ignored, ' \
           'and one that differs only in letter case is stored under the tracked spelling' do
        normalize report('repository' => 'other/repo')
        other_repository_counts = [CodeAnalysisRun.count, AnalyzedFile.count]

        normalize report('repository' => 'Acme/Shop')

        assert_equal [0, 0], other_repository_counts
        assert_equal 'acme/shop', CodeAnalysisRun.sole.repository
      end

      test 'a report for the second tracked repository is stored under it' do
        ProviderConnection.for('github').update!(settings: { 'repo' => 'acme/shop, acme/api' })

        normalize report('repository' => 'Acme/Api')

        assert_equal 'acme/api', CodeAnalysisRun.sole.repository
        assert_equal ['acme/api'], AnalyzedFile.distinct.pluck(:repository)
      end

      test 'a report in a version this code does not know raises and stores nothing' do
        assert_raises(Normalizer::UnsupportedVersion) { normalize report('version' => 2) }

        assert_equal [0, 0], [CodeAnalysisRun.count, AnalyzedFile.count]
      end

      test 'a report with more duplication smells than its files hold raises and stores nothing' do
        assert_raises(Normalizer::InconsistentSmells) { normalize report('duplication_smells' => 5) }

        assert_equal [0, 0], [CodeAnalysisRun.count, AnalyzedFile.count]
      end

      test 'a report with a file missing its path raises and keeps the analyzed files already stored' do
        normalize report
        broken = newer_report_without_cart
        broken['files'][1].delete('path')

        assert_raises(KeyError) { normalize broken }

        assert_equal FIXTURE_FILES, analyzed_files
        assert_equal 1, CodeAnalysisRun.count
      end

      private

      def normalize(payload)
        Normalizer.new.call(ProviderEvent.new(provider: 'qlty', event_type: 'report', payload:))
      end

      def report(changes = {})
        JSON.parse(file_fixture('providers/qlty/report.json').read).merge(changes)
      end

      def newer_report_without_cart
        newer = report('commit_sha' => 'b' * 40, 'analyzed_at' => '2026-12-12T10:25:00Z')
        newer['files'] = newer['files'].reject { it['path'] == 'app/javascript/cart.js' }
        newer
      end

      def analyzed_files
        AnalyzedFile.order(:path).pluck(:path, :complexity, :smells, :debt_minutes, :lines)
      end
    end
  end
end
