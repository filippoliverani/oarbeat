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

  def change_line(sample_size:, previous_sample_size:, **readings)
    few = [sample_size, previous_sample_size].any? { too_few?(it) }
    Metrics::Change.new(few:, **readings).to_s
  end

  def tile_state(provider:, sample_size:)
    return :not_connected if ProviderConnection.for(provider).sync_state == :not_connected

    sample_state(sample_size)
  end

  def deploys_state(sample_size)
    ProviderConnection.deploys_connected? ? sample_state(sample_size) : :not_connected
  end

  def sample_state(sample_size)
    return :empty if sample_size.zero?

    too_few?(sample_size) ? :few : :ok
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
end
