# frozen_string_literal: true

require 'test_helper'

module Providers
  module Datadog
    class NormalizerTest < ActiveSupport::TestCase
      TRIGGERED_AT = Time.utc(2026, 12, 3, 11)
      RESOLVED_AT = Time.utc(2026, 12, 3, 11, 48)

      setup do
        ProviderConnection.create!(provider: 'datadog', enabled: true, settings: { 'prod_tags' => 'env:prod' })
      end

      test 'Triggered then Recovered yields one resolved incident with both timestamps' do
        normalize 'monitor_alert', fixture('monitor_triggered')

        normalize 'monitor_alert', fixture('monitor_recovered')

        assert_resolved Incident.sole
      end

      test 'Recovered arriving before Triggered still ends resolved with both timestamps' do
        normalize 'monitor_alert', fixture('monitor_recovered')

        normalize 'monitor_alert', fixture('monitor_triggered')

        assert_resolved Incident.sole
      end

      test 'normalizing the Triggered event twice leaves one incident' do
        2.times { normalize 'monitor_alert', fixture('monitor_triggered') }

        assert_equal ['48213307:6118524837463715', 'triggered', 'P2'],
                     Incident.sole.values_at(:external_id, :status, :severity)
      end

      test 'an alert carrying the production tag after a comma and a space creates an incident' do
        normalize 'monitor_alert', fixture('monitor_triggered')

        assert_equal ['48213307', '[Triggered on {service:web}] Web error rate above 5%', TRIGGERED_AT],
                     Incident.sole.values_at(:monitor_id, :monitor_name, :triggered_at)
      end

      test 'an alert without the production tags creates no incident' do
        normalize 'monitor_alert', fixture('monitor_triggered').merge('tags' => 'monitor, env:staging, service:web')

        assert_equal 0, Incident.count
      end

      test 'a Warn transition creates no incident' do
        result = normalize 'monitor_alert', fixture('monitor_warn')

        assert_equal [:ignored, 0], [result, Incident.count]
      end

      test 'a monitor state that went OK before an incident triggered leaves that incident open' do
        normalize 'monitor_alert', fixture('monitor_triggered')

        normalize 'monitor_state', { 'monitor_id' => '48213307', 'overall_state' => 'OK',
                                     'overall_state_modified' => '2026-12-02T09:00:00+00:00' }

        assert_equal ['triggered', nil], Incident.sole.values_at(:status, :resolved_at)
      end

      private

      def assert_resolved(incident)
        assert_equal ['resolved', TRIGGERED_AT, RESOLVED_AT], incident.values_at(:status, :triggered_at, :resolved_at)
      end

      def normalize(event_type, payload)
        Normalizer.new.call(ProviderEvent.new(provider: 'datadog', event_type:, payload:))
      end

      def fixture(name)
        JSON.parse(file_fixture("providers/datadog/#{name}.json").read)
      end
    end
  end
end
