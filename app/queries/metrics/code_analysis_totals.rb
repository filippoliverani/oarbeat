# frozen_string_literal: true

module Metrics
  class CodeAnalysisTotals < Base
    COLUMNS = %i[analyzed_at smells_count duplication_smells_count debt_minutes complexity lines].freeze

    Result = Data.define(:latest, :read_at, :count, :series)
    Reading = Data.define(:smells, :duplication_smells, :debt_minutes, :complexity, :lines) do
      def structure_smells = smells - duplication_smells

      def debt_hours = (debt_minutes / 60.0).round

      def complexity_per_1000_lines = ((complexity * 1000.0 / lines).round(1) unless lines.zero?)
    end

    def call(granularity: :week)
      in_range = reports_in_range
      timeline = [*latest_before_range, *in_range]
      read_at, latest = timeline.last

      Result.new(latest:, read_at:, count: in_range.size, series: series(timeline, granularity))
    end

    private

    def runs
      CodeAnalysisRun.tracked
    end

    def reports_in_range
      readings(runs.where(analyzed_at: time_range).order(:analyzed_at, :id))
    end

    def latest_before_range
      readings(runs.where(analyzed_at: ...time_range.begin).order(analyzed_at: :desc, id: :desc).limit(1))
    end

    def readings(scope)
      scope.pluck(*COLUMNS).map { |analyzed_at, *totals| [analyzed_at, Reading.new(*totals)] }
    end

    def series(timeline, granularity)
      pending = timeline.dup
      reading = nil
      buckets(granularity).index_with do |bucket_date|
        ends_at = bucket_end(bucket_date, granularity)
        reading = pending.shift.last while pending.any? && pending.first.first <= ends_at
        reading
      end
    end

    def bucket_end(bucket_date, granularity)
      (granularity == :week ? bucket_date.end_of_week(:monday) : bucket_date).end_of_day
    end
  end
end
