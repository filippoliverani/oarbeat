# frozen_string_literal: true

module MetricsHelper
  def format_duration(minutes)
    return if minutes.nil?
    return "#{minutes.round} min" if minutes < 90
    return "#{(minutes / 60.0).round} h" if minutes < 2880

    format('%.1f d', minutes / 1440.0)
  end

  def duration_since(time)
    format_duration((Time.current - time) / 60)
  end

  def change_line(current:, previous:, n:, previous_n:, kind:, days:) # rubocop:disable Metrics/ParameterLists, Naming/MethodParameterName -- both periods' values and sample sizes; n is the sample size the tile prints
    return 'Too few to trend' if too_few_to_trend?(current, previous, n, previous_n, kind)
    return rate_change(current - previous, days) if kind == :rate

    pct = (current - previous).fdiv(previous) * 100
    return 'Same as prior' if pct.abs <= 5

    kind == :duration ? duration_change(pct) : count_change(pct, days)
  end

  def tile_state(provider:, n:) # rubocop:disable Naming/MethodParameterName -- n is the sample size the tile prints
    return :not_connected if ProviderConnection.for(provider).sync_state == :not_connected
    return :empty if n.zero?
    return :few if n < 5

    :ok
  end

  def date_range(start_date, end_date)
    "#{start_date.strftime('%b %-d')} – #{end_date.strftime('%b %-d')}"
  end

  def between_dates(filters)
    "between #{filters.start_date.strftime('%b %-d')} and #{filters.end_date.strftime('%b %-d')}"
  end

  def chart_date(date, filters)
    date.strftime(filters.longer_than_a_year? ? '%b %-d, %Y' : '%b %-d')
  end

  private

  def too_few_to_trend?(current, previous, sample_size, previous_sample_size, kind)
    current.nil? || previous.nil? || sample_size < 5 || previous_sample_size < 5 || (kind != :rate && previous.zero?)
  end

  def duration_change(pct)
    "#{pct.abs.round}% #{pct.negative? ? 'faster' : 'slower'}"
  end

  def count_change(pct, days)
    "#{pct.positive? ? 'Up' : 'Down'} #{pct.abs.round}% on prior #{days} days"
  end

  def rate_change(diff, days)
    return 'Same as prior' if diff.abs <= 1

    "#{diff.positive? ? 'Up' : 'Down'} #{diff.abs.round} points on prior #{days} days"
  end
end
