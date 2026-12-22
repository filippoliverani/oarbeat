# frozen_string_literal: true

module Metrics
  class CodeAnalysisTotals < Base
    COLUMNS = %i[repository analyzed_at smells_count duplication_smells_count debt_minutes complexity lines].freeze

    Result = Data.define(:latest, :read_at, :count, :series)
    Report = Data.define(:repository, :analyzed_at, :reading)
    Reading = Data.define(:smells, :duplication_smells, :debt_minutes, :complexity, :lines) do
      def +(other) = with(**to_h.merge(other.to_h) { |_total, mine, theirs| mine + theirs })

      def structure_smells = smells - duplication_smells

      def debt_hours = (debt_minutes / 60.0).round

      def complexity_per_1000_lines = ((complexity * 1000.0 / lines).round(1) unless lines.zero?)
    end

    def call(granularity: :week)
      in_range = reports_in_range
      timelines = [*latest_before_range, *in_range].group_by(&:repository).values
      newest = timelines.map(&:last)

      Result.new(latest: total(newest.map(&:reading)), read_at: newest.map(&:analyzed_at).max,
                 count: in_range.size, series: series(timelines, granularity))
    end

    private

    def runs
      CodeAnalysisRun.tracked.in_repository(repository)
    end

    def reports_in_range
      reports(runs.where(analyzed_at: time_range).order(:analyzed_at, :id))
    end

    def latest_before_range
      latest = runs.where(analyzed_at: ...time_range.begin).select('DISTINCT ON (repository) code_analysis_runs.*')
                   .order(:repository, analyzed_at: :desc, id: :desc)
      reports(CodeAnalysisRun.from(latest, :code_analysis_runs))
    end

    def reports(scope)
      scope.pluck(*COLUMNS).map do |repository, analyzed_at, *totals|
        Report.new(repository:, analyzed_at:, reading: Reading.new(*totals))
      end
    end

    def series(timelines, granularity)
      by_repository = timelines.map { repository_series(it, granularity) }
      buckets(granularity).index_with { |bucket_date| total(by_repository.filter_map { it[bucket_date] }) }
    end

    def total(readings)
      readings.reduce(:+) # rubocop:disable Performance/Sum -- sum starts from 0, which is not a Reading
    end

    def repository_series(timeline, granularity)
      pending = timeline.dup
      reading = nil
      buckets(granularity).index_with do |bucket_date|
        ends_at = bucket_end(bucket_date, granularity)
        reading = pending.shift.reading while pending.any? && pending.first.analyzed_at <= ends_at
        reading
      end
    end

    def bucket_end(bucket_date, granularity)
      (granularity == :week ? bucket_date.end_of_week(:monday) : bucket_date).end_of_day
    end
  end
end
