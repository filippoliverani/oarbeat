# frozen_string_literal: true

module Providers
  module Qlty
    class ReportedFile
      attr_reader :path

      def self.measured(stat, smells_by_path)
        path = stat.fetch('path')
        new(path:, complexity: stat.fetch('complexity'), lines: stat.fetch('codeLines'),
            smells: smells_by_path.fetch(path, []))
      end

      def initialize(path:, smells:, complexity: nil, lines: nil)
        @path = path
        @smells = smells
        @complexity = complexity
        @lines = lines
      end

      def to_h
        {
          'path' => path, 'complexity' => complexity, 'lines' => lines, 'smells' => smells.size,
          'debt_minutes' => smells.sum { it['debt_minutes'] }
        }
      end

      private

      attr_reader :complexity, :lines, :smells
    end
  end
end
