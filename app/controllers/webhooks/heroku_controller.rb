# frozen_string_literal: true

module Webhooks
  class HerokuController < BaseController
    private

    def provider = 'heroku'

    def signature_valid?(raw_body)
      hmac_valid?(
        secret: connection.credential('webhook_secret'),
        body: raw_body,
        given: request.headers['Heroku-Webhook-Hmac-SHA256'],
        encoding: :base64
      )
    end

    def event_attributes(payload)
      {
        event_type: "#{payload['resource']}:#{payload['action']}",
        external_id: payload.fetch('id'),
        occurred_at: payload['created_at']
      }
    end
  end
end
