# frozen_string_literal: true

module Metrics
  class TimeToRestore < Base
    Result = Data.define(:p50_minutes, :count, :open_count, :incidents)
    Recovery = Data.define(:id, :monitor_name, :triggered_at, :minutes, :deployment_id)

    def call
      recoveries = resolved_incidents.map { recovery(it) }

      Result.new(p50_minutes: percentile(recoveries.map(&:minutes), 50), count: recoveries.size,
                 open_count: incidents.open.count, incidents: recoveries)
    end

    private

    def incidents
      Incident.in_repository(repository).where(triggered_at: time_range)
    end

    def resolved_incidents
      incidents.resolved.order(:triggered_at, :id)
    end

    def recovery(incident)
      Recovery.new(id: incident.id, monitor_name: incident.monitor_name, triggered_at: incident.triggered_at,
                   minutes: incident.minutes_to_restore, deployment_id: incident.deployment_id)
    end
  end
end
