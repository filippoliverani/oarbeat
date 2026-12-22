# frozen_string_literal: true

class DeploymentsController < ApplicationController
  def index # rubocop:disable Metrics/AbcSize -- one line per instance variable the list reads
    @filters = Metrics::Filters.from_params(params)
    @failed_ids = Deployment.failed_ids(@filters.time_range, repository: @filters.repository).to_set
    @rework_ids = Deployment.rework_ids(@filters.time_range, repository: @filters.repository).to_set
    @list_filter = list_filter
    @pagy, @deployments = pagy(:offset, listed_deployments.order(deployed_at: :desc), limit: 50)
    @shipped = Deployment.shipped_pull_requests(@deployments.map(&:id))
  end

  def show
    @deployment = Deployment.find(params.expect(:id))
    @rolled_back_by = @deployment.rolled_back_by
    @incidents = @deployment.incidents.order(:triggered_at, :id)
    @failed = @rolled_back_by.present? || @incidents.any?
    @pull_requests = shipped_pull_requests
    @median_lead_time_hours = median(@pull_requests.map(&:lead_time_hours))
  end

  private

  def shipped_pull_requests
    PullRequest.deployed.where(shipped: { id: @deployment.id }).order(Arel.sql('lead_time_hours').desc).to_a
  end

  def median(values)
    sorted = values.compact.sort
    return if sorted.empty?

    (sorted[(sorted.size - 1) / 2] + sorted[sorted.size / 2]) / 2.0
  end

  def list_filter
    return :failed if params[:failed] == 'true'

    :rework if params[:rework] == 'true'
  end

  def listed_deployments
    scope = Deployment.production_succeeded.in_repository(@filters.repository).where(deployed_at: @filters.time_range)
    case @list_filter
    when :failed then scope.where(id: @failed_ids.to_a)
    when :rework then scope.where(id: @rework_ids.to_a)
    else scope
    end
  end
end
