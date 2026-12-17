# frozen_string_literal: true

module Metrics
  class DeploymentFrequency < Base
    Result = Data.define(:total, :per_week, :days_per_deploy, :series)

    def call(granularity: :day)
      deployed_ats = Deployment.production_succeeded.where(deployed_at: time_range).pluck(:deployed_at)

      Result.new(total: deployed_ats.size,
                 per_week: (deployed_ats.size / (days / 7.0)).round(1),
                 days_per_deploy: (days.fdiv(deployed_ats.size) if deployed_ats.any?),
                 series: series(deployed_ats, granularity))
    end

    private

    def series(deployed_ats, granularity)
      counts = deployed_ats.map { bucket(it, granularity) }.tally
      buckets(granularity).index_with { counts.fetch(it, 0) }
    end
  end
end
