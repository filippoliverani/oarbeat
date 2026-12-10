# frozen_string_literal: true

class AttributionRule < ApplicationRecord
  MATCHERS = %w[commit_trailer pr_label author_login].freeze

  enum :attribution, { human: 1, ai_assisted: 2, agent: 3 }, validate: true

  validates :matcher, inclusion: { in: MATCHERS }
  validates :pattern, presence: true
  validate :pattern_compiles

  scope :ordered, -> { order(:position, :id) }

  def self.next_position
    maximum(:position).to_i + 1
  end

  def regexp
    @regexp ||= Regexp.new(pattern, Regexp::IGNORECASE, timeout: 1)
  end

  def move(direction)
    rules = self.class.ordered.to_a
    index = rules.index(self) + (direction == :up ? -1 : 1)
    return unless index.between?(0, rules.size - 1)

    swap_position_with(rules[index])
  end

  private

  def swap_position_with(neighbour)
    own = position
    transaction do
      update!(position: neighbour.position)
      neighbour.update!(position: own)
    end
  end

  def pattern_compiles
    Regexp.new(pattern.to_s)
  rescue RegexpError => e
    errors.add(:pattern, "is not a valid regular expression: #{e.message}")
  end
end
