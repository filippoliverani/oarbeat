# frozen_string_literal: true

module Metrics
  Filters = Data.define(:start_date, :end_date, :preset, :granularity, :attribution, :repository) do
    include DateSpan

    def self.from_params(params, today: Date.current)
      preset, start_date, end_date = range_from(params, today)

      new(start_date:, end_date:, preset:,
          granularity: granularity_from(params[:granularity], start_date, end_date),
          attribution: params[:attribution].presence_in(PullRequest.attributions.keys),
          repository: ProviderConnection.repository_named(params[:repository]))
    end

    def date_range
      start_date..end_date
    end

    def longer_than_a_year?
      days > 365
    end

    def previous
      with(start_date: start_date - days, end_date: start_date - 1, preset: 'custom')
    end

    def query_args
      { start_date:, end_date:, attribution:, repository: }
    end

    def to_query
      query = { range: preset, attribution:, repository: }.compact
      return query unless preset == 'custom'

      query.merge(start_date: start_date.iso8601, end_date: end_date.iso8601)
    end

    class << self
      private

      def range_from(params, today)
        case params[:range]
        when '7d', '90d' then preset_range(params[:range], today)
        when 'quarter' then ['quarter', today.beginning_of_quarter, today]
        when 'custom' then custom_range(params, today)
        else default_range(today)
        end
      end

      def custom_range(params, today)
        start_date = Date.iso8601(params[:start_date])
        end_date = Date.iso8601(params[:end_date])
        return default_range(today) if start_date > end_date

        ['custom', [start_date, end_date.prev_year(2) + 1].max, end_date]
      rescue Date::Error, TypeError
        default_range(today)
      end

      def default_range(today)
        preset_range('30d', today)
      end

      def preset_range(preset, today)
        [preset, today - (preset.to_i - 1), today]
      end

      def granularity_from(value, start_date, end_date)
        return value.to_sym if %w[day week].include?(value)

        (end_date - start_date).to_i < 31 ? :day : :week
      end
    end
  end
end
