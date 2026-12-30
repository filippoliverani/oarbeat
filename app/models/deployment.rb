# frozen_string_literal: true

class Deployment < ApplicationRecord
  include RepositoryScoped

  PRODUCTION = 'production'

  DURING_INCIDENT = <<~SQL.squish
    incidents.triggered_at <= deployments.deployed_at
      AND (incidents.resolved_at IS NULL OR incidents.resolved_at > deployments.deployed_at)
  SQL

  has_many :commits, dependent: :nullify
  has_many :incidents, dependent: :nullify

  scope :production_succeeded, -> { where(environment: PRODUCTION, status: 'succeeded') }

  def self.record!(source:, id:, repository: nil, **attributes)
    external_id = source == 'heroku' ? id : "#{source}:#{id}"
    upsert( # rubocop:disable Rails/SkipsModelValidations -- nil-dropping upsert keeps stored values
      { external_id:, source:, repository: ProviderConnection.resolve_repository(repository),
        environment: PRODUCTION, **attributes }.compact, unique_by: :external_id
    )
    find_by!(external_id:).tap do |deployment|
      IncidentCorrelator.call
      LinkDeploymentJob.perform_later(deployment)
    end
  end

  def self.several_services?
    production_succeeded.distinct.count(:service) > 1
  end

  # Each succeeded production deploy with a commit, with the commit of the deploy before it in the same service
  # and the time that deploy was stored.
  def self.with_previous_commit
    windowed = production_succeeded.where.not(commit_sha: nil).select(
      'deployments.*',
      'LAG(commit_sha) OVER (PARTITION BY repository, service ORDER BY deployed_at, id) AS previous_commit_sha',
      'LAG(created_at) OVER (PARTITION BY repository, service ORDER BY deployed_at, id) AS previous_created_at'
    )
    unscoped.from(windowed, :deployments).order(:deployed_at, :id)
  end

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

  def self.failed_ids(range, repository: nil)
    with_next = production_succeeded.in_repository(repository).select(
      :id, :deployed_at,
      'LEAD(is_rollback) OVER (PARTITION BY repository, service ORDER BY deployed_at, id) AS next_is_rollback'
    )
    unscoped.from(with_next, :deployments).where(deployed_at: range)
            .where('deployments.next_is_rollback OR EXISTS ' \
                   '(SELECT 1 FROM incidents WHERE incidents.deployment_id = deployments.id)')
            .pluck(:id)
  end

  def self.rework_ids(range, repository: nil)
    incidents = Incident.in_repository(repository).where(DURING_INCIDENT)
    production_succeeded.in_repository(repository).where(deployed_at: range).where(incidents.arel.exists).pluck(:id)
  end

  def link_commits(shas)
    Commit.where(sha: shas)
          .where('deployment_id IS NULL OR deployment_id IN (SELECT id FROM deployments WHERE deployed_at > ?)',
                 deployed_at)
          .update_all(deployment_id: id) # rubocop:disable Rails/SkipsModelValidations -- one statement links the whole range
  end

  def label
    return "v#{version}" if version.present?

    commit_sha&.first(7) || external_id.last(7)
  end

  def rolled_back_by
    successor = Deployment.production_succeeded.where(repository:, service:)
                          .where('deployed_at > ?', deployed_at).order(:deployed_at).first
    successor if successor&.is_rollback
  end
end
