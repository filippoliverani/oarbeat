# frozen_string_literal: true

class DeploymentsController < ApplicationController
  def index
    @filters = Metrics::Filters.from_params(params)
    @pagy, @deployments = pagy(:offset, deployments_in_range.order(deployed_at: :desc), limit: 50)
    @pr_counts = Deployment.pull_request_counts(@deployments.map(&:id))
  end

  def show
    @deployment = Deployment.find(params.expect(:id))
    @rolled_back_by = next_deployment if next_deployment&.is_rollback
    @pull_requests = PullRequest.deployed.where(shipped: { id: @deployment.id })
                                .order(Arel.sql('lead_time_hours').desc)
  end

  private

  def deployments_in_range
    Deployment.production_succeeded.where(deployed_at: @filters.time_range)
  end

  def next_deployment
    @next_deployment ||= Deployment.production_succeeded.where('deployed_at > ?', @deployment.deployed_at)
                                   .order(:deployed_at).first
  end
end
