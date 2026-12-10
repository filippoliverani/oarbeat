# frozen_string_literal: true

module Webhooks
  class JiraController < BaseController
    SIGNATURE_METHODS = %w[sha256 sha384 sha512].freeze

    private

    def provider = 'jira'

    def signature_valid?(raw_body)
      method, signature = request.headers['X-Hub-Signature'].to_s.split('=', 2)
      return false unless SIGNATURE_METHODS.include?(method)

      hmac_valid?(secret: connection.credential('webhook_secret'), body: raw_body, given: signature, encoding: :hex,
                  digest: method)
    end

    def event_attributes(payload)
      {
        event_type: payload.fetch('webhookEvent'),
        external_id: request.headers['X-Atlassian-Webhook-Identifier'].presence ||
          "#{payload['webhookEvent']}:#{payload.dig('issue', 'id')}:#{payload['timestamp']}",
        occurred_at: Time.zone.at(payload['timestamp'].to_i / 1000.0)
      }
    end
  end
end
