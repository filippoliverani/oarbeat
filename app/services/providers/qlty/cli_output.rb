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
        (measured_files + unmeasured_files).sort_by { it['path'] }.map do |file|
          file.merge(smell_totals(smells_by_path.fetch(file['path'], [])))
        end
      end

      def unmeasured_files
        (smells_by_path.keys - measured_files.pluck('path')).map do |path|
          { 'path' => path, 'complexity' => nil, 'lines' => nil }
        end
      end

      def smells_by_path
        @smells_by_path ||= listed_smells.group_by { it['path'] }
      end

      def measured_files
        @measured_files ||= metrics.fetch('stats').filter_map do |stat|
          next unless stat.fetch('kind') == 'COMPONENT_TYPE_FILE'

          { 'path' => stat.fetch('path'), 'complexity' => stat.fetch('complexity'), 'lines' => stat.fetch('codeLines') }
        end
      end

      def smell_totals(listed)
        { 'smells' => listed.size, 'debt_minutes' => listed.sum { it['debt_minutes'] } }
      end
    end
  end
end
