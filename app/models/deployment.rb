# frozen_string_literal: true

class Deployment < ApplicationRecord
  has_many :commits, dependent: :nullify
  has_many :incidents, dependent: :nullify

  scope :production_succeeded, -> { where(environment: 'production', status: 'succeeded') }

  def self.pull_request_counts(ids)
    Commit.where(deployment_id: ids)
          .joins('INNER JOIN pull_requests ON pull_requests.merge_commit_sha = commits.sha')
          .group(:deployment_id).count
  end

  def rolled_back_by
    successor = Deployment.production_succeeded.where('deployed_at > ?', deployed_at).order(:deployed_at).first
    successor if successor&.is_rollback
  end
end
