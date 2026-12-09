# frozen_string_literal: true

module Attributable
  extend ActiveSupport::Concern

  included do
    enum :attribution, { unknown: 0, human: 1, ai_assisted: 2, agent: 3 }, prefix: true
  end
end
