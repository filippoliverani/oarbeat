# frozen_string_literal: true

module Providers
  class ErrorResponse
    DEFAULT_RETRY_AFTER = 60

    def initialize(response)
      @response = response
    end

    def error
      return RateLimited.new(message, status:, body:, reset_at:) if rate_limited?

      ApiError.for_status(status).new(message || ApiError.name, status:, body:)
    end

    private

    attr_reader :response

    delegate :body, :headers, :json, :status, to: :response, private: true

    def rate_limited?
      status == 429
    end

    def reset_at
      Time.current + (retry_after || DEFAULT_RETRY_AFTER).to_i
    end

    def retry_after
      headers['retry-after']
    end

    def message
      stated_message
    rescue JSON::ParserError
      body
    end

    def stated_message
      json['message']
    end
  end
end
