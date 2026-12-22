# frozen_string_literal: true

require 'test_helper'

module Providers
  module Jira
    class ClientTest < ActiveSupport::TestCase
      test 'a site URL without https sends no request, so the credentials never travel in clear' do
        connection = ProviderConnection.new(
          provider: 'jira', settings: { 'site_url' => 'http://acme.atlassian.net' },
          credentials: { 'email' => 'ops@example.com', 'api_token' => 't' }
        )

        error = assert_raises(ApiError) { Client.new(connection, http: fake_http).verify }

        assert_equal ['The Jira site URL must start with https://', []], [error.message, fake_http.requests]
      end

      test 'a stored site URL outside atlassian.net sends no request, so the credentials never leave' do
        connection = ProviderConnection.new(
          provider: 'jira', settings: { 'site_url' => 'https://attacker.example' },
          credentials: { 'email' => 'ops@example.com', 'api_token' => 't' }
        )

        assert_raises(ApiError) { Client.new(connection, http: fake_http).verify }

        assert_empty fake_http.requests
      end
    end
  end
end
