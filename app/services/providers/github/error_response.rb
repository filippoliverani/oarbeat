# frozen_string_literal: true

module Providers
  module Github
    class ErrorResponse < Providers::ErrorResponse
      private

      def rate_limited?
        [403, 429].include?(status) && (retry_after || quota_spent?)
      end

      def reset_at
        retry_after ? super : Time.zone.at(headers['x-ratelimit-reset'].to_i)
      end

      def quota_spent?
        headers['x-ratelimit-remaining'] == '0'
      end
    end
  end
end
