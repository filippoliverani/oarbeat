# frozen_string_literal: true

class DeploymentsController < ApplicationController
  def index
    @filters = Metrics::Filters.from_params(params)
    @pagy, @deployments = pagy(:offset, deployments_in_range.order(deployed_at: :desc), limit: 50)
    @pr_counts = Deployment.pull_request_counts(@deployments.map(&:id))
  end

  def show
    @deployment = Deployment.find(params.expect(:id))
    @rolled_back_by = @deployment.rolled_back_by
    @pull_requests = PullRequest.deployed.where(shipped: { id: @deployment.id })
                                .order(Arel.sql('lead_time_hours').desc)
  end

  private

  def deployments_in_range
    Deployment.production_succeeded.where(deployed_at: @filters.time_range)
  end
end
