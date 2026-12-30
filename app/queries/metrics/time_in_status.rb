# frozen_string_literal: true

module Metrics
  class TimeInStatus < Base
    Result = Data.define(:completed_count, :count, :statuses)
    Status = Data.define(:name, :median_hours, :count)
    Visit = Data.define(:issue_id, :status, :hours, :position)
    StatusVisits = Data.define(:visits) do
      def name = visits.map(&:status).tally.max_by { |_name, seen| seen }.first

      def hours_per_issue = visits_per_issue.map { it.sum(&:hours) }

      def mean_first_position
        visits_per_issue.sum { it.map(&:position).min }.fdiv(visits_per_issue.size)
      end

      private

      def visits_per_issue = visits.group_by(&:issue_id).values
    end

    def call
      visits = status_changes.group_by(&:first).flat_map { |issue_id, rows| visits_of(issue_id, rows) }

      Result.new(completed_count: completed.count, count: visits.map(&:issue_id).uniq.size, statuses: statuses(visits))
    end

    private

    def completed
      @completed ||= Issue.with_pull_requests(attribution:, repository:).where(completed_at: time_range)
    end

    def status_changes
      IssueStatusChange.where(issue_id: completed.select(:id)).order(:issue_id, :changed_at, :id)
                       .pluck(:issue_id, :to_status, :changed_at)
    end

    def visits_of(issue_id, rows)
      rows.each_cons(2).with_index.map do |((_, status, entered_at), (_, _, left_at)), position|
        Visit.new(issue_id:, status:, hours: (left_at - entered_at) / 1.hour, position:)
      end
    end

    def statuses(visits)
      visits.group_by { it.status.downcase }.values.map { StatusVisits.new(it) }
            .sort_by { [it.mean_first_position, it.name] }.map { status(it.name, it.hours_per_issue) }
    end

    def status(name, hours)
      Status.new(name:, median_hours: percentile(hours, 50), count: hours.size)
    end
  end
end
