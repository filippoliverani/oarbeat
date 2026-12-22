# frozen_string_literal: true

module Metrics
  class DeploymentReworkRate < Base
    include DeployShare

    Result = Data.define(:rate, :rework, :total, :series)

    def call(granularity: :week)
      Result.new(**deploy_share(Deployment.rework_ids(time_range, repository:), key: :rework, granularity:))
    end
  end
end
