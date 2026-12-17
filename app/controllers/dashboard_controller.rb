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
    @change_failure_rate, @previous_change_failure_rate = both_periods { change_failure_rate(it) }
    @time_to_restore, @previous_time_to_restore = both_periods { time_to_restore(it) }
    @rework_rate, @previous_rework_rate = both_periods { rework_rate(it) }
    @indicator_sources = indicator_sources
  end

  def indicator_sources
    args = @filters.query_args
    { pr_size: Metrics::PrSize.new(**args).call(threshold: ProviderConnection.pr_size_threshold),
      merge_frequency: Metrics::MergeFrequency.new(**args).call,
      cycle_time: Metrics::CycleTimeBreakdown.new(**args).call(granularity: @filters.granularity),
      churn: Metrics::CodeChurn.new(**args).call,
      lead_time: @lead_time }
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

  def change_failure_rate(filters)
    Metrics::ChangeFailureRate.new(**filters.query_args).call(granularity: filters.granularity)
  end

  def time_to_restore(filters)
    Metrics::TimeToRestore.new(**filters.query_args).call
  end

  def rework_rate(filters)
    Metrics::DeploymentReworkRate.new(**filters.query_args).call(granularity: filters.granularity)
  end

  def annotations(filters)
    Annotation.in_range(filters.date_range).load
  end
end
