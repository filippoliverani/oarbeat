# frozen_string_literal: true

class IssuesController < ApplicationController
  SORT_COLUMNS = [
    ListSort::Column.new('completed_at', 'Completed', 'issues.completed_at', :time),
    ListSort::Column.new('bounces', 'Bounces', <<~SQL.squish, :count),
      (SELECT COUNT(*) FROM issue_status_changes
        WHERE issue_status_changes.issue_id = issues.id AND #{IssueStatusChange::RETURNS_TO_EARLIER_STATUS})
    SQL
    ListSort::Column.new('pull_requests', 'PRs',
                         '(SELECT COUNT(*) FROM pull_requests WHERE pull_requests.jira_issue_key = issues.external_id)',
                         :count)
  ].freeze

  helper_method :bounced?

  def index
    @filters = Metrics::Filters.from_params(params)
    @sort = list_sort
    @pagy, @issues = pagy(:offset, @sort.apply(listed_issues), limit: 50)
    @bounces = IssueStatusChange.bounces.where(issue_id: @issues.map(&:id)).order(:changed_at).group_by(&:issue_id)
    @pull_request_counts = PullRequest.where(jira_issue_key: @issues.map(&:external_id)).group(:jira_issue_key).count
  end

  private

  def list_sort
    ListSort.from_params(params, columns: SORT_COLUMNS, default: 'completed_at')
  end

  def listed_issues
    issues = Issue.with_pull_requests(attribution: @filters.attribution, repository: @filters.repository)
                  .where(completed_at: @filters.time_range)
    bounced? ? issues.where(id: IssueStatusChange.bounces.select(:issue_id)) : issues
  end

  def bounced?
    params[:bounced] == 'true'
  end
end
