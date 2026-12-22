# frozen_string_literal: true

module Webhooks
  class DeploysController < BaseController
    SIGNATURE_HEADER = 'X-Oarbeat-Signature'

    private

    def provider = 'deploys'

    def signature_valid?(raw_body)
      hmac_valid?(
        secret: connection.credential('webhook_secret'),
        body: raw_body,
        given: request.headers[SIGNATURE_HEADER],
        prefix: 'sha256='
      )
    end

    def event_attributes(payload)
      return {} if payload.values_at('id', 'commit_sha', 'status').any?(&:blank?)

      {
        event_type: 'deploy',
        external_id: "#{Providers::Deploys::Normalizer.deploy_key(payload)}:#{payload['status']}",
        occurred_at: Time.iso8601(payload.fetch('deployed_at'))
      }
    end
  end
end
