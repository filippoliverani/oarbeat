# frozen_string_literal: true

module Metrics
  Change = Data.define(:kind, :current, :previous, :few, :days, :unit) do
    include ActiveSupport::NumberHelper

    def initialize(unit: nil, **) = super

    def to_s
      return snapshot_change if kind == :snapshot
      return 'Too few to trend' if too_few_to_trend?
      return rate_change if kind == :rate
      return 'Same as prior' if percent.abs <= 5

      kind == :duration ? duration_change : count_change
    end

    private

    def too_few_to_trend?
      missing? || few || (kind != :rate && previous.zero?)
    end

    def missing? = current.nil? || previous.nil?

    def difference = current - previous

    def percent = difference.fdiv(previous) * 100

    def duration_change
      "#{percent.abs.round}% #{percent.negative? ? 'faster' : 'slower'}"
    end

    def count_change
      on_prior("#{direction} #{percent.abs.round}%")
    end

    def rate_change
      return 'Same as prior' if difference.abs <= 1

      on_prior("#{direction} #{difference.abs.round} points")
    end

    def snapshot_change
      return 'No earlier report to compare' if missing?
      return 'Same as prior' if exact_difference.zero?

      on_prior([direction, number_to_delimited(exact_difference.abs), unit].compact.join(' '))
    end

    def exact_difference
      exact = current.to_d - previous.to_d
      exact.frac.zero? ? exact.to_i : exact
    end

    def direction = current > previous ? 'Up' : 'Down'

    def on_prior(text)
      days ? "#{text} on prior #{days} days" : text
    end
  end
end
