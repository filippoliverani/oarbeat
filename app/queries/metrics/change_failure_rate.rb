# frozen_string_literal: true

module Metrics
  class ChangeFailureRate < Base
    include DeployShare

    Result = Data.define(:rate, :failed, :total, :series, :counts_incidents)

    def call(granularity: :week)
      failed_ids = Deployment.failed_ids(time_range, repository:)
      Result.new(**deploy_share(failed_ids, key: :failed, granularity:),
                 counts_incidents: Incident.exists?(deployment_id: failed_ids))
    end
  end
end
