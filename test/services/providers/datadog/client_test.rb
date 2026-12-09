# frozen_string_literal: true

require 'test_helper'

module Providers
  module Datadog
    class ClientTest < ActiveSupport::TestCase
      API = 'https://api.datadoghq.com/api/v1'

      test 'verify fails when Datadog accepts the API key but rejects the application key' do
        fake_http.stub_get("#{API}/validate", body: { 'valid' => true })
        fake_http.stub_get("#{API}/monitor", status: 403, body: { 'errors' => ['Forbidden'] },
                                             params: { page_size: 1 })

        error = assert_raises(ApiError) { client.verify }

        assert_equal 403, error.status
      end

      private

      def client
        Client.new(ProviderConnection.new(provider: 'datadog', credentials: { 'api_key' => 'k', 'app_key' => 'wrong' }),
                   http: fake_http)
      end
    end
  end
end
