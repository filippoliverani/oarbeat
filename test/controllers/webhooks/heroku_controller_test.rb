# frozen_string_literal: true

require 'test_helper'

module Webhooks
  class HerokuControllerTest < ActionDispatch::IntegrationTest
    SECRET = 'whsec_heroku_shared'

    test 'a release signed with the base64 HMAC is accepted with 202' do
      connect_heroku
      body = release_body

      deliver body

      assert_response :accepted
      assert_equal %w[release:create 4b4a2f3e-1c55-4f0e-9d3a-6b1f0c2e7a01],
                   ProviderEvent.sole.values_at(:event_type, :external_id)
    end

    test 'a wrong HMAC is rejected with 401' do
      connect_heroku

      deliver release_body, signature: Base64.strict_encode64('0' * 32)

      assert_response :unauthorized
      assert_equal 0, ProviderEvent.count
    end

    private

    def connect_heroku
      ProviderConnection.create!(provider: 'heroku', enabled: true, credentials: { 'webhook_secret' => SECRET })
    end

    def release_body
      file_fixture('providers/heroku/release_create.json').read
    end

    def deliver(body, signature: sign(body))
      headers = { 'Content-Type' => 'application/json', 'Heroku-Webhook-Hmac-SHA256' => signature }

      post webhooks_heroku_path, params: body, headers:
    end

    def sign(body)
      Base64.strict_encode64(OpenSSL::HMAC.digest('SHA256', SECRET, body))
    end
  end
end
