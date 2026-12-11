# frozen_string_literal: true

module Providers
  module Qlty
    class Normalizer < BaseNormalizer
      class UnsupportedVersion < StandardError; end
      class InconsistentSmells < StandardError; end

      FILES_PER_INSERT = 1_000

      handle 'report', with: :report

      private

      def report(payload)
        raise UnsupportedVersion, "report version #{payload['version'].inspect}" unless payload['version'] == 1

        repository = ProviderConnection.tracked_repository
        return :ignored unless tracked?(payload, repository) && payload['branch'] == tracked_branch

        store(payload, repository)
        connection.update!(last_synced_at: Time.current)
      end

      def tracked?(payload, repository)
        repository.present? && payload['repository'].to_s.casecmp?(repository)
      end

      def tracked_branch
        connection.setting('branch', 'main')
      end

      def store(payload, repository)
        files = payload.fetch('files')
        analyzed_at = Time.iso8601(payload.fetch('analyzed_at'))
        raise InconsistentSmells, 'more duplication smells than file smells' if duplication_over_smells?(payload, files)

        ApplicationRecord.transaction do
          connection.lock!
          upsert_run(payload, files, repository:, analyzed_at:)
          replace_files(files, repository) if analyzed_at >= CodeAnalysisRun.where(repository:).latest_analyzed_at
        end
      end

      def duplication_over_smells?(payload, files)
        payload.fetch('duplication_smells') > files.sum { it.fetch('smells') }
      end

      def upsert_run(payload, files, repository:, analyzed_at:)
        CodeAnalysisRun.upsert( # rubocop:disable Rails/SkipsModelValidations -- replay writes the same run again
          { repository:, commit_sha: payload.fetch('commit_sha'), analyzed_at:, **totals(payload, files) },
          unique_by: %i[repository commit_sha]
        )
      end

      def totals(payload, files)
        {
          files_count: files.size,
          smells_count: files.sum { it.fetch('smells') },
          duplication_smells_count: payload.fetch('duplication_smells'),
          debt_minutes: files.sum { it.fetch('debt_minutes') },
          complexity: files.sum { it['complexity'].to_i },
          lines: files.sum { it['lines'].to_i }
        }
      end

      def replace_files(files, repository)
        AnalyzedFile.where(repository:).delete_all
        files.each_slice(FILES_PER_INSERT) do |slice|
          AnalyzedFile.insert_all(slice.map { analyzed_file(it, repository) }) # rubocop:disable Rails/SkipsModelValidations -- a whole snapshot in slices of 1,000
        end
      end

      def analyzed_file(file, repository)
        {
          repository:, path: file.fetch('path'), complexity: file['complexity'], lines: file['lines'],
          smells: file.fetch('smells'), debt_minutes: file.fetch('debt_minutes')
        }
      end
    end
  end
end
