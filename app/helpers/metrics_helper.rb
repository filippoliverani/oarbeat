# frozen_string_literal: true

module MetricsHelper
  def format_duration(minutes)
    return if minutes.nil?
    return "#{minutes.round} min" if minutes < 90
    return "#{(minutes / 60.0).round} h" if minutes < 2880

    format('%.1f d', minutes / 1440.0)
  end

  def effort(minutes)
    hours, rest = minutes.divmod(60)
    return "#{rest} min" if hours.zero?

    rest.zero? ? "#{hours} h" : "#{hours} h #{rest} min"
  end

  def change_from_prior_report(change)
    return 'Same' if change.zero?

    "#{change.positive? ? 'Up' : 'Down'} #{number_with_delimiter(change.abs)}"
  end

  def duration_since(time)
    format_duration((Time.current - time) / 60)
  end

  def change_line(current:, previous:, n:, previous_n:, kind:, days:, unit: nil) # rubocop:disable Metrics/ParameterLists, Naming/MethodParameterName -- both periods' values and sample sizes; n is the sample size the tile prints
    return snapshot_change(current, previous, days, unit) if kind == :snapshot
    return 'Too few to trend' if too_few_to_trend?(current, previous, n, previous_n, kind)
    return rate_change(current - previous, days) if kind == :rate

    pct = (current - previous).fdiv(previous) * 100
    return 'Same as prior' if pct.abs <= 5

    kind == :duration ? duration_change(pct) : count_change(pct, days)
  end

  def tile_state(n:, provider: nil, exact: false, # rubocop:disable Naming/MethodParameterName -- n is the sample size the tile prints
                 connected: ProviderConnection.for(provider).sync_state != :not_connected)
    return :not_connected unless connected
    return :ok if exact
    return :empty if n.zero?
    return :few if too_few?(n)

    :ok
  end

  # The design system's n < 5 rule: a value computed from fewer than 5 items shows muted, untrended and unranked.
  def too_few?(sample_size) = sample_size < 5

  def cycle_time_takeaway(result)
    stage = result.slowest_stage
    return if stage.nil? || too_few?(result.stage_counts[stage])

    median = format_duration(result.public_send(:"#{stage}_hours") * 60)
    "#{t("stages.#{stage}")} is the longest stage, with a median of #{median}."
  end

  def dora_level_pill(metric, value)
    level = DoraLevel.for(metric, value)
    return if level.nil?

    level_pill(level)
  end

  def level_pill(name)
    tag.span(name, class: 'inline-block rounded-control border border-hairline px-1 text-center text-ink')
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
    current.nil? || previous.nil? || too_few?(sample_size) || too_few?(previous_sample_size) ||
      (kind != :rate && previous.zero?)
  end

  def duration_change(pct)
    "#{pct.abs.round}% #{pct.negative? ? 'faster' : 'slower'}"
  end

  def count_change(pct, days)
    on_prior("#{pct.positive? ? 'Up' : 'Down'} #{pct.abs.round}%", days)
  end

  def snapshot_change(current, previous, days, unit)
    return 'No earlier report to compare' if current.nil? || previous.nil?

    diff = exact_difference(current, previous)
    return 'Same as prior' if diff.zero?

    amount = [number_with_delimiter(diff.abs), unit].compact.join(' ')
    on_prior("#{diff.positive? ? 'Up' : 'Down'} #{amount}", days)
  end

  def exact_difference(current, previous)
    diff = current.to_d - previous.to_d
    diff.frac.zero? ? diff.to_i : diff
  end

  def rate_change(diff, days)
    return 'Same as prior' if diff.abs <= 1

    on_prior("#{diff.positive? ? 'Up' : 'Down'} #{diff.abs.round} points", days)
  end

  def on_prior(text, days)
    return text unless days

    "#{text} on prior #{days} days"
  end
end
