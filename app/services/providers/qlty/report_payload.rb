# frozen_string_literal: true

module Providers
  module Qlty
    class ReportPayload
      attr_reader :analyzed_at, :files

      def initialize(payload)
        @payload = payload
        @files = payload.fetch('files')
        @analyzed_at = Time.iso8601(payload.fetch('analyzed_at'))
      end

      def commit_sha
        payload.fetch('commit_sha')
      end

      def smells
        payload.fetch('smells', [])
      end

      def duplication_over_smells?
        duplication_smells_count > smells_count
      end

      def run_attributes
        {
          commit_sha:, analyzed_at:, files_count: files.size, smells_count:, duplication_smells_count:,
          debt_minutes: files.sum { it.fetch('debt_minutes') },
          complexity: files.sum { it['complexity'].to_i },
          lines: files.sum { it['lines'].to_i }
        }
      end

      private

      attr_reader :payload

      def duplication_smells_count
        payload.fetch('duplication_smells')
      end

      def smells_count
        files.sum { it.fetch('smells') }
      end
    end
  end
end
