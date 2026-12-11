# frozen_string_literal: true

class CodeRating
  LIMITS = { 'A' => 30, 'B' => 60, 'C' => 120, 'D' => 240 }.freeze

  def self.for(debt_minutes)
    return if debt_minutes.nil?

    LIMITS.find { |_, limit| debt_minutes <= limit }&.first || 'F'
  end
end
