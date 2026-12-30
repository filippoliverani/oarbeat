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
      identifier = request.headers['X-Atlassian-Webhook-Identifier']
      Providers::Jira::WebhookDelivery.new(payload, identifier:).event_attributes
    end
  end
end
