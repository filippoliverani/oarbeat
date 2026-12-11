# frozen_string_literal: true

class PeopleController < ApplicationController
  Stats = Data.define(:pr_size, :lead_time, :review_load, :reviewer_activity, :cycle_time, :churn, :attribution)

  before_action { head :not_found unless sees_person?(params[:login]) }

  helper_method :threshold

  def show
    @login = params[:login]
    return head :not_found unless contributor?

    @filters = Metrics::Filters.from_params(params)
    @person = stats(@filters, login: @login)
    @previous = stats(@filters.previous, login: @login)
    @team = stats(@filters)
    @medians = Metrics::ContributorMedians.new(**@filters.query_args).call
    load_settings_state
  end

  private

  def load_settings_state
    @jira_connected = ProviderConnection.for('jira').sync_state != :not_connected
    @jira_matched = JiraIdentity.mapped_to(@login).exists?
    @rules_exist = AttributionRule.exists?
    load_in_progress if @jira_matched
  end

  def load_in_progress
    @stale_after = ProviderConnection.stale_after
    @in_progress = WorkInProgress.new(stale_after: @stale_after, assignee_login: @login).call
  end

  def contributor?
    return false if Contributor.excluded?(@login)

    PullRequest.exists?(author: @login) || PrReview.exists?(reviewer: @login)
  end

  def threshold
    @threshold ||= ProviderConnection.pr_size_threshold
  end

  def stats(filters, login: nil)
    args = filters.query_args
    Stats.new(**authored_stats(**args, author: login, contributors_only: true),
              reviewer_activity: Metrics::ReviewerActivity.new(**args, reviewer: login).call)
  end

  def authored_stats(**authored)
    { pr_size: Metrics::PrSize.new(**authored).call(threshold:),
      lead_time: Metrics::LeadTimeForChanges.new(**authored).call,
      review_load: Metrics::ReviewLoad.new(**authored).call,
      cycle_time: Metrics::CycleTimeBreakdown.new(**authored).call,
      churn: Metrics::CodeChurn.new(**authored).call,
      attribution: Metrics::AttributionShare.new(**authored).call }
  end
end
