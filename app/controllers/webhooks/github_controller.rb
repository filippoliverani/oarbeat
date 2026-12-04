# frozen_string_literal: true

module Webhooks
  class GithubController < BaseController
    private

    def provider = 'github'

    def signature_valid?(raw_body)
      hmac_valid?(
        secret: connection.credential('webhook_secret'),
        body: raw_body,
        given: request.headers['X-Hub-Signature-256'],
        encoding: :hex,
        prefix: 'sha256='
      )
    end

    def event_attributes(_payload)
      { event_type: request.headers['X-GitHub-Event'], external_id: request.headers['X-GitHub-Delivery'] }
    end
  end
end
