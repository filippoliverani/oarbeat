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

  def move_up = move_by(-1)

  def move_down = move_by(1)

  private

  def move_by(offset)
    rules = self.class.ordered.to_a
    index = rules.index(self) + offset
    return unless index.between?(0, rules.size - 1)

    swap_position_with(rules[index])
  end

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
