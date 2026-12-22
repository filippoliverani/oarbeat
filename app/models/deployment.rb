# frozen_string_literal: true

class Deployment < ApplicationRecord
  PRODUCTION = 'production'

  DURING_INCIDENT = <<~SQL.squish
    EXISTS (
      SELECT 1 FROM incidents
      WHERE incidents.triggered_at <= deployments.deployed_at
        AND (incidents.resolved_at IS NULL OR incidents.resolved_at > deployments.deployed_at)
    )
  SQL

  has_many :commits, dependent: :nullify
  has_many :incidents, dependent: :nullify

  scope :production_succeeded, -> { where(environment: PRODUCTION, status: 'succeeded') }

  def self.pull_request_counts(ids)
    Commit.where(deployment_id: ids)
          .joins('INNER JOIN pull_requests ON pull_requests.merge_commit_sha = commits.sha')
          .group(:deployment_id).count
  end

  # The pull requests each deploy shipped, latest merge first, keyed by deploy id.
  def self.shipped_pull_requests(ids)
    PullRequest.joins('INNER JOIN commits ON commits.sha = pull_requests.merge_commit_sha')
               .where(commits: { deployment_id: ids })
               .select('pull_requests.*', 'commits.deployment_id AS shipped_deployment_id')
               .order(merged_at: :desc, id: :desc)
               .group_by(&:shipped_deployment_id)
  end

  def self.failed_ids(range)
    with_next = production_succeeded.select(
      :id, :deployed_at, 'LEAD(is_rollback) OVER (ORDER BY deployed_at, id) AS next_is_rollback'
    )
    unscoped.from(with_next, :deployments).where(deployed_at: range)
            .where('deployments.next_is_rollback OR EXISTS ' \
                   '(SELECT 1 FROM incidents WHERE incidents.deployment_id = deployments.id)')
            .pluck(:id)
  end

  def self.rework_ids(range)
    production_succeeded.where(deployed_at: range).where(DURING_INCIDENT).pluck(:id)
  end

  def rolled_back_by
    successor = Deployment.production_succeeded.where('deployed_at > ?', deployed_at).order(:deployed_at).first
    successor if successor&.is_rollback
  end
end
