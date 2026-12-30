# frozen_string_literal: true

require 'test_helper'

module Webhooks
  class JiraControllerTest < ActionDispatch::IntegrationTest
    SECRET = 'jira-webhook-secret'

    setup do
      ProviderConnection.create!(provider: 'jira', enabled: true, credentials: { 'webhook_secret' => SECRET })
    end

    test 'a delivery signed as sha256=<hmac> is accepted' do
      deliver body, signature: "sha256=#{OpenSSL::HMAC.hexdigest('sha256', SECRET, body)}"

      assert_response :accepted
      assert_equal ['jira:issue_updated', 'b6d1f1a4-5d3c-4c1e-9a62-1f0c7e3a9d11', Time.utc(2026, 12, 3, 10)],
                   ProviderEvent.sole.values_at(:event_type, :external_id, :occurred_at)
    end

    test 'a delivery without an identifier is stored under its event, issue and time' do
      deliver body, signature: "sha256=#{OpenSSL::HMAC.hexdigest('sha256', SECRET, body)}", identifier: nil

      assert_response :accepted
      assert_equal 'jira:issue_updated:10042:1796292000000', ProviderEvent.sole.external_id
    end

    test 'a wrong signature is rejected with 401' do
      deliver body, signature: "sha256=#{OpenSSL::HMAC.hexdigest('sha256', 'not-the-secret', body)}"

      assert_response :unauthorized
      assert_equal 0, ProviderEvent.count
    end

    test 'a signature with an unknown method is rejected with 401' do
      deliver body, signature: "md5=#{OpenSSL::HMAC.hexdigest('md5', SECRET, body)}"

      assert_response :unauthorized
      assert_equal 0, ProviderEvent.count
    end

    private

    def body
      file_fixture('providers/jira/issue_updated_in_progress.json').read
    end

    def deliver(body, signature:, identifier: 'b6d1f1a4-5d3c-4c1e-9a62-1f0c7e3a9d11')
      headers = { 'Content-Type' => 'application/json', 'X-Hub-Signature' => signature,
                  'X-Atlassian-Webhook-Identifier' => identifier }.compact

      post webhooks_jira_path, params: body, headers:
    end
  end
end
