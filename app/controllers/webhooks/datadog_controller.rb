# frozen_string_literal: true

module Webhooks
  class DatadogController < BaseController
    PAYLOAD_TEMPLATE = '{"id":"$ID","monitor_id":"$ALERT_ID","cycle_key":"$ALERT_CYCLE_KEY",' \
                       '"transition":"$ALERT_TRANSITION","title":"$ALERT_TITLE","priority":"$ALERT_PRIORITY",' \
                       '"tags":"$TAGS","date":"$DATE"}'

    private

    def provider = 'datadog'

    def signature_valid?(_raw_body) = token_valid?

    def event_attributes(payload)
      {
        event_type: 'monitor_alert',
        external_id: payload.fetch('id'),
        occurred_at: Time.zone.at(payload.fetch('date').to_i / 1000.0)
      }
    end
  end
end
