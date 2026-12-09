# frozen_string_literal: true

module Providers
  module Datadog
    class Normalizer < BaseNormalizer
      handle 'monitor_alert', with: :monitor_alert
      handle 'monitor_state', with: :monitor_state

      private

      def monitor_alert(payload)
        return :ignored unless production?(payload)

        case payload['transition']
        when 'Triggered' then upsert_incident(triggered_attributes(payload))
        when 'Recovered' then upsert_incident(recovered_attributes(payload))
        else return :ignored
        end
        IncidentCorrelator.call
      end

      def monitor_state(payload)
        return :ignored unless payload['overall_state'] == 'OK'

        Incident.where(monitor_id: payload['monitor_id'].to_s, status: 'triggered')
                .where(triggered_at: ..payload['overall_state_modified'])
                .update_all(status: 'resolved', resolved_at: payload['overall_state_modified']) # rubocop:disable Rails/SkipsModelValidations -- resolves every alerting incident of the monitor at once
      end

      def upsert_incident(attributes)
        upsert(Incident, attributes, unique_by: :external_id) # rubocop:disable Rails/SkipsModelValidations -- BaseNormalizer#upsert
      end

      def triggered_attributes(payload)
        external_id = incident_external_id(payload)
        {
          external_id:, status: ('triggered' unless resolved?(external_id)), triggered_at: alert_time(payload),
          monitor_id: payload['monitor_id'], monitor_name: payload['title'], severity: payload['priority']
        }
      end

      def recovered_attributes(payload)
        { external_id: incident_external_id(payload), status: 'resolved', resolved_at: alert_time(payload) }
      end

      def production?(payload)
        required = tags(connection.setting('prod_tags'))
        required.empty? || (required - tags(payload['tags'])).empty?
      end

      def resolved?(external_id)
        Incident.where(external_id:).where.not(resolved_at: nil).exists?
      end

      def incident_external_id(payload)
        "#{payload['monitor_id']}:#{payload['cycle_key']}"
      end

      def alert_time(payload)
        Time.zone.at(payload['date'].to_i / 1000.0)
      end

      def tags(string)
        string.to_s.split(',').map(&:strip).reject(&:empty?)
      end
    end
  end
end
