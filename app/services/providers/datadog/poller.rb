# frozen_string_literal: true

module Providers
  module Datadog
    class Poller < BasePoller
      DELETED_MONITOR = { 'overall_state' => 'OK' }.freeze

      def self.backfillable? = false

      def each_page(since:, cursor: nil) # rubocop:disable Lint/UnusedMethodArgument -- poller contract; Datadog only reconciles alerting monitors
        yield monitor_envelopes, nil
      end

      private

      def monitor_envelopes
        Incident.where(status: 'triggered').where.not(monitor_id: nil).distinct.pluck(:monitor_id)
                .filter_map { monitor_envelope(it) }
      end

      def monitor_envelope(monitor_id)
        monitor = client.monitor(monitor_id) || DELETED_MONITOR
        modified = monitor['overall_state_modified'] || Time.current.iso8601
        external_id = "poll:monitor:#{monitor_id}:#{modified}"
        return if seen?(external_id)

        {
          event_type: 'monitor_state', external_id:, occurred_at: modified,
          payload: { 'monitor_id' => monitor_id, 'overall_state' => monitor['overall_state'],
                     'overall_state_modified' => modified }
        }
      end
    end
  end
end
