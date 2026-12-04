# frozen_string_literal: true

module Providers
  class RateLimited < ApiError
    attr_reader :reset_at

    def initialize(message = nil, reset_at:, **)
      super(message, **)
      @reset_at = reset_at
    end

    def retry_in
      (reset_at - Time.current).clamp(5, 3660)
    end
  end
end
