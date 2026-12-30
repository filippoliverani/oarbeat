# frozen_string_literal: true

module HomeHelper
  SAMPLE_DEPLOYS = lambda {
    random = Random.new(2026)
    positions = (0..89).reject { [5, 6].include?(it % 7) }.flat_map do |day|
      Array.new(random.rand(3)) { ((day + random.rand) / 90.0).round(4) }
    end
    kinds = Hash.new(:deploy).merge(17 => :failed, 18 => :rollback, 41 => :failed)
    positions.each_with_index.map { |position, index| [position, kinds[index]] }
  }.call.freeze

  SAMPLE_INCIDENT = [SAMPLE_DEPLOYS[41].first, 0.025].freeze
end
