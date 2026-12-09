# frozen_string_literal: true

require 'test_helper'

module Providers
  module Datadog
    class PollerTest < ActiveSupport::TestCase
      include ActiveJob::TestHelper

      API = 'https://api.datadoghq.eu/api/v1/monitor'

      test 'a poll resolves a triggered incident whose monitor is back to OK and leaves one whose monitor ' \
           'is still alerting' do
        connection = ProviderConnection.create!(provider: 'datadog', enabled: true,
                                                settings: { 'site' => 'datadoghq.eu' },
                                                credentials: { 'api_key' => 'k', 'app_key' => 'a' })
        recovered = trigger('111')
        alerting = trigger('222')
        fake_http.stub_get("#{API}/111", body: monitor(111, 'OK', modified: '2026-12-03T11:40:00+00:00'))
        fake_http.stub_get("#{API}/222", body: monitor(222, 'Alert', modified: '2026-12-03T10:58:00+00:00'))

        perform_enqueued_jobs { poll(connection) }

        assert_equal ['resolved', Time.utc(2026, 12, 3, 11, 40)], recovered.reload.values_at(:status, :resolved_at)
        assert_equal ['triggered', nil], alerting.reload.values_at(:status, :resolved_at)
      end

      test 'a poll resolves the incident of a monitor deleted in Datadog and still checks the other monitors' do
        travel_to Time.utc(2026, 12, 3, 12)
        connection = ProviderConnection.create!(provider: 'datadog', enabled: true,
                                                settings: { 'site' => 'datadoghq.eu' },
                                                credentials: { 'api_key' => 'k', 'app_key' => 'a' })
        deleted = trigger('111')
        recovered = trigger('222')
        fake_http.stub_get("#{API}/111", status: 404, body: { 'errors' => ['Monitor not found'] })
        fake_http.stub_get("#{API}/222", body: monitor(222, 'OK', modified: '2026-12-03T11:40:00+00:00'))

        perform_enqueued_jobs { poll(connection) }

        assert_equal [%w[resolved resolved], [Time.utc(2026, 12, 3, 12), Time.utc(2026, 12, 3, 11, 40)]],
                     [[deleted, recovered].map { it.reload.status }, [deleted, recovered].map(&:resolved_at)]
      end

      private

      def poll(connection)
        poller = Poller.new(connection)
        poller.each_page(since: 1.day.ago) { |envelopes, _next_cursor| poller.ingest_page(envelopes) }
      end

      def trigger(monitor_id)
        Incident.create!(external_id: "#{monitor_id}:cycle", monitor_id:, status: 'triggered',
                         triggered_at: Time.utc(2026, 12, 3, 10, 55))
      end

      def monitor(id, overall_state, modified:)
        { 'id' => id, 'overall_state' => overall_state, 'overall_state_modified' => modified }
      end
    end
  end
end
