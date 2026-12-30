# frozen_string_literal: true

module LeadingIndicatorsHelper
  Indicator = Data.define(:label, :value, :sample, :few, :path)

  MOVES = {
    deploys: %i[pr_size merge_frequency deploy_time],
    lead_time: %i[pickup_time review_time deploy_time],
    change_failure_rate: %i[pr_size churn],
    time_to_restore: %i[deploy_time lead_time]
  }.freeze

  PLACES = {
    pr_size: [:code_health, 'tile-pr-size'],
    merge_frequency: [:flow, 'tile-merge-frequency'],
    pickup_time: [:flow, 'cycle-time'],
    review_time: [:flow, 'cycle-time'],
    deploy_time: [:flow, 'cycle-time'],
    churn: [:code_health, 'tile-14-day-churn'],
    lead_time: [:delivery, 'tile-lead-time']
  }.freeze

  def leading_indicators(metric, sources, filters)
    MOVES.fetch(metric).filter_map do |name|
      reading = send(:"#{name}_reading", sources)
      Indicator.new(**reading, path: indicator_path(name, filters)) if reading
    end
  end

  private

  def indicator_path(name, filters)
    page, anchor = PLACES.fetch(name)
    public_send(:"#{page}_path", filters.to_query.merge(anchor:))
  end

  def pr_size_reading(sources)
    pr_size = sources.fetch(:pr_size)
    reading('PR size', pr_size.median_loc, pr_size.count, 'merged PR') { "#{number_with_delimiter(it.round)} lines" }
  end

  def merge_frequency_reading(sources)
    merge_frequency = sources.fetch(:merge_frequency)
    reading('Merge frequency', merge_frequency.per_contributor_per_week, merge_frequency.merged_count,
            'merged PR') { "#{number_with_precision(it, precision: 1)} a week per contributor" }
  end

  def pickup_time_reading(sources) = stage_reading('pickup', sources)

  def review_time_reading(sources) = stage_reading('review', sources)

  def deploy_time_reading(sources) = stage_reading('deploy', sources)

  def stage_reading(stage, sources)
    cycle_time = sources.fetch(:cycle_time)
    hours = cycle_time.public_send(:"#{stage}_hours")
    reading("#{t("stages.#{stage}")} time", hours, cycle_time.stage_counts[stage], 'PR') { format_duration(it * 60) }
  end

  def churn_reading(sources)
    churn = sources.fetch(:churn)
    reading('14-day churn', churn.churn_percent, churn.count, 'PR') { number_to_percentage(it, precision: 0) }
  end

  def lead_time_reading(sources)
    lead_time = sources.fetch(:lead_time)
    reading('Lead time', lead_time.p50_hours, lead_time.count, 'PR') { format_duration(it * 60) }
  end

  def reading(label, figure, sample_size, unit)
    return if figure.nil?

    few = too_few?(sample_size)
    sample = few ? "Based on #{pluralize(sample_size, unit)}" : pluralize(sample_size, unit)
    { label:, value: yield(figure), sample:, few: }
  end
end
