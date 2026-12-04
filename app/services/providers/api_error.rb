# frozen_string_literal: true

module Providers
  class ApiError < StandardError
    attr_reader :body, :status

    def initialize(message = nil, status:, body:)
      super(message)
      @status = status
      @body = body
    end
  end
end
