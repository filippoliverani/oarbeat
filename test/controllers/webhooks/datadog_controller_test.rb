# frozen_string_literal: true

require 'test_helper'

module Webhooks
  class DatadogControllerTest < ActionDispatch::IntegrationTest
    TOKEN = 'datadog-shared-token'

    test 'a delivery with the shared token is accepted' do
      connect_datadog

      deliver alert_body, token: TOKEN

      assert_response :accepted
      assert_equal ['monitor_alert', '7392610184529101234', Time.utc(2026, 12, 3, 11)],
                   ProviderEvent.sole.values_at(:event_type, :external_id, :occurred_at)
    end

    test 'a delivery with a wrong or missing token is rejected with 401' do
      connect_datadog

      deliver alert_body, token: 'not-the-token'
      wrong_token_status = response.status
      deliver alert_body, token: nil

      assert_equal [401, 401], [wrong_token_status, response.status]
      assert_equal 0, ProviderEvent.count
    end

    private

    def connect_datadog
      ProviderConnection.create!(provider: 'datadog', enabled: true, credentials: { 'webhook_token' => TOKEN })
    end

    def alert_body
      file_fixture('providers/datadog/monitor_triggered.json').read
    end

    def deliver(body, token:)
      headers = { 'Content-Type' => 'application/json', 'X-Oarbeat-Token' => token }.compact

      post webhooks_datadog_path, params: body, headers:
    end
  end
end
