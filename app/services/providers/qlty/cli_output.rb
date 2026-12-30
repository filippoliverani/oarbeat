# frozen_string_literal: true

module Providers
  module Qlty
    class CliOutput
      def initialize(metrics:, smells:)
        raise ArgumentError, 'metrics is not an object' unless metrics.is_a?(Hash)
        raise ArgumentError, 'stats is not a list of objects' unless objects?(metrics.fetch('stats'))
        raise ArgumentError, 'smells is not a list of objects' unless objects?(smells)

        @metrics = metrics
        @smells = smells
      end

      def to_report(repository:, commit_sha:, branch:, analyzed_at:)
        {
          'version' => 1, 'repository' => repository, 'commit_sha' => commit_sha, 'branch' => branch,
          'analyzed_at' => analyzed_at, 'duplication_smells' => duplication_smells, 'files' => files,
          'smells' => listed_smells
        }
      end

      private

      attr_reader :metrics, :smells

      def objects?(list) = list.is_a?(Array) && list.all?(Hash)

      def listed_smells
        @listed_smells ||= smells.map { listed_smell(it) }
      end

      def listed_smell(smell)
        location = smell.fetch('location')
        range = location.fetch('range')
        {
          'path' => location.fetch('path'), 'start_line' => range.fetch('startLine'),
          'end_line' => range.fetch('endLine'), 'rule' => smell.fetch('ruleKey'),
          'category' => smell.fetch('category').delete_prefix('CATEGORY_').downcase,
          'debt_minutes' => smell.fetch('effortMinutes'), 'message' => smell.fetch('message')
        }
      end

      def duplication_smells = listed_smells.count { it['category'] == 'duplication' }

      def files
        (measured_files + unmeasured_files).sort_by(&:path).map(&:to_h)
      end

      def measured_files
        @measured_files ||= metrics.fetch('stats').select { it.fetch('kind') == 'COMPONENT_TYPE_FILE' }
                                   .map { ReportedFile.measured(it, smells_by_path) }
      end

      def unmeasured_files
        smells_by_path.except(*measured_files.map(&:path)).map { |path, smells| ReportedFile.new(path:, smells:) }
      end

      def smells_by_path
        @smells_by_path ||= listed_smells.group_by { it['path'] }
      end
    end
  end
end
