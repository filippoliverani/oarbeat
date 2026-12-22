# frozen_string_literal: true

require 'test_helper'

module Webhooks
  class GithubControllerTest < ActionDispatch::IntegrationTest
    SECRET = 'whsec_github_shared'

    test 'a correctly signed delivery is stored and answered with 202' do
      connect_github
      body = ping_body

      deliver body, delivery_id: 'delivery-1'

      assert_response :accepted
      event = ProviderEvent.sole

      assert_equal JSON.parse(body), event.payload
      assert_enqueued_with job: ProcessProviderEventJob, args: [event]
    end

    test 'a delivery with a wrong signature is rejected with 401 and not stored' do
      connect_github

      deliver ping_body, delivery_id: 'delivery-1', signature: "sha256=#{'0' * 64}"

      assert_response :unauthorized
      assert_equal 0, ProviderEvent.count
    end

    test 'the same delivery id sent twice is stored once and enqueues one job' do
      connect_github

      2.times { deliver ping_body, delivery_id: 'delivery-1' }

      assert_response :accepted
      assert_equal 1, ProviderEvent.count
      assert_enqueued_jobs 1, only: ProcessProviderEventJob
    end

    test 'a delivery for a disabled connection gets 404' do
      connect_github(enabled: false)

      deliver ping_body, delivery_id: 'delivery-1'

      assert_response :not_found
    end

    test 'a signed delivery without a delivery id header is rejected with 400 and not stored' do
      connect_github

      deliver ping_body, delivery_id: nil

      assert_response :bad_request
      assert_equal 0, ProviderEvent.count
    end

    private

    def connect_github(enabled: true)
      ProviderConnection.create!(provider: 'github', enabled:, credentials: { 'webhook_secret' => SECRET })
    end

    def ping_body
      file_fixture('providers/github/ping.json').read
    end

    def deliver(body, delivery_id:, signature: sign(body))
      headers = {
        'Content-Type' => 'application/json',
        'X-GitHub-Event' => 'ping',
        'X-GitHub-Delivery' => delivery_id,
        'X-Hub-Signature-256' => signature
      }.compact

      post webhooks_github_path, params: body, headers:
    end

    def sign(body)
      "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', SECRET, body)}"
    end
  end
end
