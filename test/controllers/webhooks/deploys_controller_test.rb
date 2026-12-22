# frozen_string_literal: true

require 'test_helper'

module Webhooks
  class DeploysControllerTest < ActionDispatch::IntegrationTest
    SECRET = 'deploys-shared-secret'
    DEPLOY = {
      'version' => 1, 'id' => 'run-42', 'service' => 'api', 'status' => 'succeeded',
      'commit_sha' => '4f0c2a9d1e7b3a5c6d8e9f00112233445566778a', 'deployed_at' => '2026-12-11T10:25:00Z'
    }.freeze

    setup do
      ProviderConnection.create!(provider: 'deploys', enabled: true, credentials: { 'webhook_secret' => SECRET })
    end

    test 'a signed deploy is accepted and stored under its service, id and status' do
      deliver DEPLOY

      assert_response :accepted
      assert_equal ['deploy', 'api:run-42:succeeded', Time.utc(2026, 12, 11, 10, 25)],
                   ProviderEvent.sole.values_at(:event_type, :external_id, :occurred_at)
    end

    test 'a deploy with a wrong or missing signature is rejected' do
      deliver DEPLOY, signature: "sha256=#{'0' * 64}"
      wrong_signature_status = response.status
      deliver DEPLOY, signature: nil

      assert_equal [401, 401], [wrong_signature_status, response.status]
      assert_equal 0, ProviderEvent.count
    end

    test 'a deploy without a commit sha is rejected' do
      deliver DEPLOY.except('commit_sha')

      assert_response :bad_request
      assert_equal 0, ProviderEvent.count
    end

    private

    def deliver(payload, signature: :valid)
      body = payload.to_json
      signature = "sha256=#{OpenSSL::HMAC.hexdigest('sha256', SECRET, body)}" if signature == :valid
      headers = { 'Content-Type' => 'application/json', 'X-Oarbeat-Signature' => signature }.compact

      post webhooks_deploys_path, params: body, headers:
    end
  end
end
