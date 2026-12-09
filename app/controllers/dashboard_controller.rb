# frozen_string_literal: true

class DashboardController < ApplicationController
  def show
    @filters = Metrics::Filters.from_params(params)
    @first_run = first_run?
    return if @first_run

    @deploys, @previous_deploys = [@filters, @filters.previous].map { deployment_frequency(it) }
    @lead_time, @previous_lead_time = [@filters, @filters.previous].map { lead_time(it) }
    @beat_strip = Metrics::BeatStrip.new(**@filters.query_args).call
    @annotations = annotations(@filters)
  end

  private

  def first_run?
    ProviderConnection.where(enabled: true).none? || (Deployment.none? && PullRequest.none?)
  end

  def deployment_frequency(filters)
    Metrics::DeploymentFrequency.new(**filters.query_args).call(granularity: filters.granularity)
  end

  def lead_time(filters)
    Metrics::LeadTimeForChanges.new(**filters.query_args).call(granularity: filters.granularity)
  end

  def annotations(filters)
    Annotation.in_range(filters.date_range).load
  end
end
