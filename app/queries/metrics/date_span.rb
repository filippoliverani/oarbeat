# frozen_string_literal: true

module Metrics
  module DateSpan
    def time_range
      start_date.beginning_of_day..end_date.end_of_day
    end

    def days
      (end_date - start_date).to_i + 1
    end
  end
end
