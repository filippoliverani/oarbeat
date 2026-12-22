# frozen_string_literal: true

module Metrics
  class TimeInStatus < Base
    Result = Data.define(:completed_count, :count, :statuses)
    Status = Data.define(:name, :median_hours, :count)
    Visit = Data.define(:issue_id, :status, :hours, :position)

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
      visits.group_by { it.status.downcase }.values
            .sort_by { [mean_first_position(it), spelling(it)] }.map { status(it) }
    end

    def status(visits)
      hours_by_issue = visits.group_by(&:issue_id).transform_values { it.sum(&:hours) }
      Status.new(name: spelling(visits), median_hours: percentile(hours_by_issue.values, 50),
                 count: hours_by_issue.size)
    end

    def mean_first_position(visits)
      first_positions = visits.group_by(&:issue_id).values.map { it.map(&:position).min }
      first_positions.sum.fdiv(first_positions.size)
    end

    def spelling(visits)
      visits.map(&:status).tally.max_by { |_name, seen| seen }.first
    end
  end
end
