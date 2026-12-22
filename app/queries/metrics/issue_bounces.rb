# frozen_string_literal: true

module Metrics
  class IssueBounces < Base
    Result = Data.define(:count, :bounced_count, :percent, :by_attribution)

    def call
      count = completed.count
      bounced_keys = completed.where(id: IssueStatusChange.bounces.select(:issue_id)).pluck(:external_id)

      Result.new(count:, bounced_count: bounced_keys.size, percent: percent(bounced_keys.size, count),
                 by_attribution: by_attribution(bounced_keys))
    end

    private

    def completed
      @completed ||= Issue.with_pull_requests(attribution:, repository:).where(completed_at: time_range)
    end

    def completed_pull_requests
      PullRequest.in_repository(repository).where(jira_issue_key: completed.select(:external_id))
    end

    def percent(bounced_count, count)
      bounced_count * 100.0 / count if count.positive?
    end

    def by_attribution(bounced_keys)
      keys_by_attribution = completed_pull_requests.distinct.pluck(:jira_issue_key, :attribution)
                                                   .group_by(&:last).transform_values { it.map(&:first) }
      PullRequest.attributions.keys.index_with do |attribution|
        keys = keys_by_attribution.fetch(attribution, [])
        [(keys & bounced_keys).size, keys.size]
      end
    end
  end
end
