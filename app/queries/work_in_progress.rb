# frozen_string_literal: true

class WorkInProgress
  STATES = %w[draft waiting_for_review in_review changes_requested approved merged deployed].freeze
  ATTENTION_STATES = %w[waiting_for_review changes_requested].freeze
  OPEN_OR_MERGED = "pull_requests.state = 'open' OR pull_requests.merged_at IS NOT NULL"
  LATEST_STATUS_CHANGE = 'DISTINCT ON (issue_status_changes.issue_id) issue_status_changes.*'

  Result = Data.define(:issues, :other_pull_requests, :stale_count, :waiting_for_review_count, :ci_failing_count)
  IssueRow = Data.define(:issue, :login, :status_since, :returned_from, :last_activity_at, :stale, :pull_requests)
  PullRequestRow = Data.define(:pull_request, :state, :ci, :latest_commit_at, :latest_review_at) do
    def last_activity_at
      [pull_request.opened_at, pull_request.head_pushed_at, latest_commit_at, latest_review_at,
       pull_request.merged_at].compact.max
    end
  end

  def initialize(stale_after:, assignee_login: nil, now: Time.current)
    @assignee_login = assignee_login
    @now = now
    @stale_after = stale_after
  end

  def call
    issue_rows = issues.map { issue_row(it) }.sort_by { quiet_first(it) }

    Result.new(issues: issue_rows, other_pull_requests: other_pull_requests.map { pull_request_rows.fetch(it.id) },
               stale_count: issue_rows.count(&:stale), **pull_request_counts)
  end

  private

  attr_reader :assignee_login, :now, :stale_after

  def issues
    @issues ||= assigned(Issue.in_progress).to_a
  end

  def assigned(issues)
    return issues unless assignee_login

    issues.where(assignee_account_id: JiraIdentity.mapped_to(assignee_login).select(:account_id))
  end

  def issue_pull_requests
    @issue_pull_requests ||= PullRequest.where(jira_issue_key: issues.map(&:external_id)).where(OPEN_OR_MERGED).to_a
  end

  def other_pull_requests
    @other_pull_requests ||= authored(PullRequest.where.not(jira_issue_key: issues.map(&:external_id))
                                                 .or(PullRequest.without_issue))
                             .where(state: 'open').by_contributors.order(:opened_at, :id).to_a
  end

  def authored(pull_requests)
    assignee_login ? pull_requests.where(author: assignee_login) : pull_requests
  end

  def pull_request_counts
    rows = pull_request_rows.values
    { waiting_for_review_count: rows.count { it.state == 'waiting_for_review' },
      ci_failing_count: rows.count { it.ci == 'failing' } }
  end

  def issue_row(issue)
    rows = rows_of(issue)
    status_since, returned_from = current_status(issue)

    last_activity_at = [status_since, *rows.map(&:last_activity_at)].compact.max
    IssueRow.new(issue:, login: logins[issue.assignee_account_id], status_since:, returned_from:, pull_requests: rows,
                 last_activity_at:, stale: stale?(last_activity_at))
  end

  def stale?(last_activity_at)
    last_activity_at.present? && now - last_activity_at > stale_after
  end

  def rows_of(issue)
    issue_pull_requests.select { it.jira_issue_key == issue.external_id }
                       .map { pull_request_rows.fetch(it.id) }.sort_by { -it.last_activity_at.to_f }
  end

  def pull_request_rows
    @pull_request_rows ||= PullRequestRows.new(issue_pull_requests + other_pull_requests).call
  end

  def current_status(issue)
    change = latest_status_changes[issue.id]
    return [issue.started_at, nil] unless change
    return [nil, nil] unless change.to_status.casecmp?(issue.status.to_s)

    [change.changed_at, (change.from_status if bounce_ids.include?(change.id))]
  end

  def quiet_first(row)
    [row.last_activity_at ? 1 : 0, row.last_activity_at.to_f, row.issue.external_id]
  end

  def latest_status_changes
    @latest_status_changes ||= IssueStatusChange.where(issue_id: issues.map(&:id))
                                                .select(LATEST_STATUS_CHANGE)
                                                .order(:issue_id, changed_at: :desc, id: :desc).index_by(&:issue_id)
  end

  def bounce_ids
    @bounce_ids ||= IssueStatusChange.bounces.where(id: latest_status_changes.values.map(&:id)).pluck(:id)
  end

  def logins
    @logins ||= JiraIdentity.where(account_id: issues.filter_map(&:assignee_account_id)).where.not(github_login: nil)
                            .pluck(:account_id, :github_login).to_h
  end
end
