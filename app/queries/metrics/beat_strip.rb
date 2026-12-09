# frozen_string_literal: true

module Metrics
  class BeatStrip < Base
    Result = Data.define(:mode, :ticks, :columns, :bands, :deploy_count, :failed_count, :incident_count)
    Tick = Data.define(:deployment_id, :version, :deployed_at, :x, :kind, :pr_count)

    TICK_LIMIT = 150

    def call
      deploy_count = deploys.count
      mode = deploy_count > TICK_LIMIT ? :columns : :ticks

      Result.new(mode:, ticks: mode == :ticks ? ticks : [], columns: mode == :columns ? columns : {}, bands: [],
                 deploy_count:, failed_count: 0, incident_count: 0)
    end

    private

    def deploys
      Deployment.production_succeeded.where(deployed_at: time_range).order(:deployed_at)
    end

    def ticks
      loaded = deploys.to_a
      pr_counts = Deployment.pull_request_counts(loaded.map(&:id))
      loaded.map do |deploy|
        Tick.new(deployment_id: deploy.id, version: deploy.version, deployed_at: deploy.deployed_at,
                 x: position(deploy.deployed_at), kind: deploy.is_rollback ? :rollback : :deploy,
                 pr_count: pr_counts.fetch(deploy.id, 0))
      end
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
