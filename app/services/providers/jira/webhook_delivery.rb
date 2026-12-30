# frozen_string_literal: true

module Providers
  module Jira
    class WebhookDelivery
      def initialize(payload, identifier:)
        @payload = payload
        @identifier = identifier
      end

      def event_attributes
        { event_type:, external_id: identifier.presence || fallback_id, occurred_at: }
      end

      private

      attr_reader :identifier, :payload

      def event_type = payload.fetch('webhookEvent')

      def fallback_id
        "#{event_type}:#{payload.dig('issue', 'id')}:#{payload['timestamp']}"
      end

      def occurred_at
        Time.zone.at(payload['timestamp'].to_i / 1000.0)
      end
    end
  end
end
