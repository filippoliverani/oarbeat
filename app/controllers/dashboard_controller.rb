# frozen_string_literal: true

class DashboardController < ApplicationController
  def show
    @filters = Metrics::Filters.from_params(params)
    @first_run = first_run?
    return if @first_run

    load_tiles
    @beat_strip = Metrics::BeatStrip.new(**@filters.query_args).call
    @annotations = annotations(@filters)
  end

  private

  def first_run?
    ProviderConnection.where(enabled: true).none? || (Deployment.none? && PullRequest.none?)
  end

  def load_tiles
    @deploys, @previous_deploys = both_periods { deployment_frequency(it) }
    @lead_time, @previous_lead_time = both_periods { lead_time(it) }
  end

  def both_periods(&)
    [@filters, @filters.previous].map(&)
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
