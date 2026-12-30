# frozen_string_literal: true

module Providers
  module Datadog
    class ErrorResponse < Providers::ErrorResponse
      private

      def retry_after
        headers['x-ratelimit-reset']
      end

      def stated_message
        Array(json['errors']).join(', ').presence || body
      end
    end
  end
end
