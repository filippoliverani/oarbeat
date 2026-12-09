# frozen_string_literal: true

module Metrics
  module DeployShare
    private

    def deploy_share(flagged_ids, key:, granularity:)
      deploys = Deployment.production_succeeded.where(deployed_at: time_range).pluck(:id, :deployed_at)
      flagged = flagged_ids.to_set

      { rate: (flagged.size * 100.0 / deploys.size unless deploys.empty?), key => flagged.size, total: deploys.size,
        series: share_series(deploys, flagged, key, granularity) }
    end

    def share_series(deploys, flagged, key, granularity)
      by_bucket = deploys.group_by { |_, deployed_at| bucket(deployed_at, granularity) }
      buckets(granularity).index_with do |bucket_date|
        ids = by_bucket.fetch(bucket_date, []).map(&:first)
        { key => ids.count { flagged.include?(it) }, total: ids.size }
      end
    end
  end
end
