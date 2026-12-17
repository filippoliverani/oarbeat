# frozen_string_literal: true

module LeadingIndicatorsHelper
  Indicator = Data.define(:label, :value, :sample, :few, :path)

  MOVES = {
    deploys: %i[pr_size merge_frequency deploy_time],
    lead_time: %i[pickup_time review_time deploy_time],
    change_failure_rate: %i[pr_size churn],
    time_to_restore: %i[deploy_time lead_time]
  }.freeze

  def leading_indicators(metric, sources, filters)
    MOVES.fetch(metric).filter_map { send(:"#{it}_indicator", sources, filters) }
  end

  private

  def pr_size_indicator(sources, filters)
    pr_size = sources.fetch(:pr_size)
    return if pr_size.median_loc.nil?

    indicator('PR size', "#{number_with_delimiter(pr_size.median_loc.round)} lines", pr_size.count, 'merged PR',
              code_health_path(filters.to_query.merge(anchor: 'tile-pr-size')))
  end

  def merge_frequency_indicator(sources, filters)
    merge_frequency = sources.fetch(:merge_frequency)
    return if merge_frequency.per_contributor_per_week.nil?

    value = "#{number_with_precision(merge_frequency.per_contributor_per_week, precision: 1)} a week per contributor"
    indicator('Merge frequency', value, merge_frequency.merged_count, 'merged PR',
              flow_path(filters.to_query.merge(anchor: 'tile-merge-frequency')))
  end

  def pickup_time_indicator(sources, filters) = stage_indicator('pickup', sources, filters)

  def review_time_indicator(sources, filters) = stage_indicator('review', sources, filters)

  def deploy_time_indicator(sources, filters) = stage_indicator('deploy', sources, filters)

  def stage_indicator(stage, sources, filters)
    cycle_time = sources.fetch(:cycle_time)
    hours = cycle_time.public_send(:"#{stage}_hours")
    return if hours.nil?

    indicator("#{t("stages.#{stage}")} time", format_duration(hours * 60), cycle_time.stage_counts[stage], 'PR',
              flow_path(filters.to_query.merge(anchor: 'cycle-time')))
  end

  def churn_indicator(sources, filters)
    churn = sources.fetch(:churn)
    return if churn.churn_percent.nil?

    indicator('14-day churn', number_to_percentage(churn.churn_percent, precision: 0), churn.count, 'PR',
              code_health_path(filters.to_query.merge(anchor: 'tile-14-day-churn')))
  end

  def lead_time_indicator(sources, filters)
    lead_time = sources.fetch(:lead_time)
    return if lead_time.p50_hours.nil?

    indicator('Lead time', format_duration(lead_time.p50_hours * 60), lead_time.count, 'PR',
              delivery_path(filters.to_query.merge(anchor: 'tile-lead-time')))
  end

  def indicator(label, value, sample_size, unit, path)
    few = too_few?(sample_size)
    sample = few ? "Based on #{pluralize(sample_size, unit)}" : pluralize(sample_size, unit)
    Indicator.new(label:, value:, sample:, few:, path:)
  end
end
