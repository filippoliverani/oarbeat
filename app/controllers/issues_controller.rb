# frozen_string_literal: true

class IssuesController < ApplicationController
  helper_method :bounced?

  def index
    @filters = Metrics::Filters.from_params(params)
    @pagy, @issues = pagy(:offset, listed_issues.order(completed_at: :desc, id: :desc), limit: 50)
    @bounces = IssueStatusChange.bounces.where(issue_id: @issues.map(&:id)).order(:changed_at).group_by(&:issue_id)
    @pull_request_counts = PullRequest.where(jira_issue_key: @issues.map(&:external_id)).group(:jira_issue_key).count
  end

  private

  def listed_issues
    issues = Issue.with_attribution(@filters.attribution).where(completed_at: @filters.time_range)
    bounced? ? issues.where(id: IssueStatusChange.bounces.select(:issue_id)) : issues
  end

  def bounced?
    params[:bounced] == 'true'
  end
end
