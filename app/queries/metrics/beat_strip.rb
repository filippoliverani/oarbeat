# frozen_string_literal: true

module Metrics
  class BeatStrip < Base
    Result = Data.define(:mode, :ticks, :columns, :bands, :deploy_count, :failed_count, :incident_count)
    Tick = Data.define(:deployment_id, :label, :deployed_at, :x, :kind, :pr_count)
    Band = Data.define(:incident_id, :x_start, :x_end, :open, :monitor_name, :triggered_at, :resolved_at)

    TICK_LIMIT = 150

    def call
      deploy_count = deploys.count
      mode = deploy_count > TICK_LIMIT ? :columns : :ticks
      bands = incident_bands

      Result.new(mode:, ticks: mode == :ticks ? ticks : [], columns: mode == :columns ? columns : {}, bands:,
                 deploy_count:, failed_count: failed_ids.size, incident_count: bands.size)
    end

    private

    def deploys
      scoped_deployments.where(deployed_at: time_range).order(:deployed_at)
    end

    def failed_ids
      @failed_ids ||= Deployment.failed_ids(time_range, repository:).to_set
    end

    def ticks
      loaded = deploys.to_a
      pr_counts = Deployment.pull_request_counts(loaded.map(&:id))
      loaded.map do |deploy|
        Tick.new(deployment_id: deploy.id, label: deploy.label, deployed_at: deploy.deployed_at,
                 x: position(deploy.deployed_at), kind: kind(deploy), pr_count: pr_counts.fetch(deploy.id, 0))
      end
    end

    def kind(deploy)
      return :failed if failed_ids.include?(deploy.id)

      deploy.is_rollback ? :rollback : :deploy
    end

    def incident_bands
      Incident.in_repository(repository).where(triggered_at: ..time_range.end)
              .and(Incident.where(resolved_at: nil).or(Incident.where(resolved_at: time_range.begin..)))
              .order(:triggered_at, :id).map { band(it) }
    end

    def band(incident)
      Band.new(incident_id: incident.id, x_start: [position(incident.triggered_at), 0.0].max,
               x_end: incident.resolved_at ? [position(incident.resolved_at), 1.0].min : 1.0,
               open: incident.resolved_at.nil?, monitor_name: incident.monitor_name,
               triggered_at: incident.triggered_at, resolved_at: incident.resolved_at)
    end

    def position(time)
      (time - time_range.begin) / days.days.to_f
    end

    def columns
      counts = deploys.pluck(:deployed_at).map { bucket(it, :day) }.tally
      buckets(:day).index_with { counts.fetch(it, 0) }
    end
  end
end
