# frozen_string_literal: true

require 'test_helper'

module Webhooks
  class QltyControllerTest < ActionDispatch::IntegrationTest
    TOKEN = 'qlty-shared-token'
    SHA = '4f0c2a9d1e7b3a5c6d8e9f00112233445566778a'

    test 'a report with the webhook token is accepted and stored under its repository and commit' do
      connect_qlty

      deliver report_body, token: TOKEN

      assert_response :accepted
      assert_equal ['report', "acme/shop@#{SHA}", Time.utc(2026, 12, 11, 10, 25)],
                   ProviderEvent.sole.values_at(:event_type, :external_id, :occurred_at)
    end

    test 'a report with a wrong or missing token is rejected with 401' do
      connect_qlty

      deliver report_body, token: 'not-the-token'
      wrong_token_status = response.status
      deliver report_body, token: nil

      assert_equal [401, 401], [wrong_token_status, response.status]
      assert_equal 0, ProviderEvent.count
    end

    test 'a report without a repository or a commit, or with an analysis time that is not a time, ' \
         'is rejected with 400' do
      connect_qlty

      deliver report_body('repository' => nil), token: TOKEN
      no_repository_status = response.status
      deliver report_body('commit_sha' => ''), token: TOKEN
      no_commit_status = response.status
      deliver report_body('analyzed_at' => 'yesterday'), token: TOKEN

      assert_equal [400, 400, 400], [no_repository_status, no_commit_status, response.status]
      assert_equal 0, ProviderEvent.count
    end

    test 'a report whose analysis time is a number is rejected with 400' do
      connect_qlty

      deliver report_body('analyzed_at' => 1_765_448_700), token: TOKEN

      assert_response :bad_request
      assert_equal 0, ProviderEvent.count
    end

    private

    def connect_qlty
      ProviderConnection.create!(provider: 'qlty', enabled: true, credentials: { 'webhook_token' => TOKEN })
    end

    def report_body(changes = {})
      JSON.parse(file_fixture('providers/qlty/report.json').read).merge(changes).to_json
    end

    def deliver(body, token:)
      headers = { 'Content-Type' => 'application/json', 'X-Oarbeat-Token' => token }.compact

      post webhooks_qlty_path, params: body, headers:
    end
  end
end
