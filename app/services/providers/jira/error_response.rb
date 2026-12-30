# frozen_string_literal: true

module Providers
  module Jira
    class ErrorResponse < Providers::ErrorResponse
      private

      def stated_message
        Array(json['errorMessages']).join(', ').presence || body
      end
    end
  end
end
