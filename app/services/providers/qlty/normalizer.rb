# frozen_string_literal: true

module Providers
  module Qlty
    class Normalizer < BaseNormalizer
      class UnsupportedVersion < StandardError; end
      class InconsistentSmells < StandardError; end

      ROWS_PER_INSERT = 1_000

      handle 'report', with: :report

      private

      def report(payload)
        raise UnsupportedVersion, "report version #{payload['version'].inspect}" unless payload['version'] == 1

        repository = ProviderConnection.repository_named(payload['repository'])
        return :ignored unless repository && payload['branch'] == tracked_branch

        store(payload, repository)
        connection.update!(last_synced_at: Time.current)
      end

      def tracked_branch
        connection.setting('branch', 'main')
      end

      def store(payload, repository)
        report = ReportPayload.new(payload)
        raise InconsistentSmells, 'more duplication smells than file smells' if report.duplication_over_smells?

        ApplicationRecord.transaction do
          connection.lock!
          upsert_run(report, repository)
          next unless report.analyzed_at >= CodeAnalysisRun.where(repository:).latest_analyzed_at

          replace_files(report.files, repository)
          replace_smells(report.smells, repository:, commit_sha: report.commit_sha)
        end
      end

      def upsert_run(report, repository)
        CodeAnalysisRun.upsert( # rubocop:disable Rails/SkipsModelValidations -- replay writes the same run again
          { repository:, **report.run_attributes }, unique_by: %i[repository commit_sha]
        )
      end

      def replace_files(files, repository)
        AnalyzedFile.where(repository:).delete_all
        files.each_slice(ROWS_PER_INSERT) do |slice|
          AnalyzedFile.insert_all(slice.map { analyzed_file(it, repository) }) # rubocop:disable Rails/SkipsModelValidations -- a whole snapshot in slices of 1,000
        end
      end

      def replace_smells(smells, repository:, commit_sha:)
        runs = CodeAnalysisRun.where(repository:)
        CodeSmell.where(code_analysis_run_id: runs.select(:id)).delete_all
        run_id = runs.where(commit_sha:).pick(:id)
        smells.each_slice(ROWS_PER_INSERT) do |slice|
          CodeSmell.insert_all(slice.map { code_smell(it, run_id) }) # rubocop:disable Rails/SkipsModelValidations -- a whole snapshot in slices of 1,000
        end
      end

      def analyzed_file(file, repository)
        {
          repository:, path: file.fetch('path'), complexity: file['complexity'], lines: file['lines'],
          smells: file.fetch('smells'), debt_minutes: file.fetch('debt_minutes')
        }
      end

      def code_smell(smell, run_id)
        {
          code_analysis_run_id: run_id, path: smell.fetch('path'), start_line: smell.fetch('start_line'),
          end_line: smell.fetch('end_line'), rule: smell.fetch('rule'), category: smell.fetch('category'),
          debt_minutes: smell.fetch('debt_minutes'), message: smell.fetch('message')
        }
      end
    end
  end
end
