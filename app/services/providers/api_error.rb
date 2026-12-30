# frozen_string_literal: true

module Providers
  class ApiError < StandardError
    attr_reader :body, :status

    def self.for_status(status)
      { 403 => Forbidden, 404 => NotFound, 422 => Unprocessable }.fetch(status, self)
    end

    def initialize(message = nil, status:, body:)
      super(message)
      @status = status
      @body = body
    end

    class Forbidden < ApiError
    end

    class NotFound < ApiError
    end

    class Unprocessable < ApiError
    end
  end
end
