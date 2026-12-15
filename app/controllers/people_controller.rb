# frozen_string_literal: true

class PeopleController < ApplicationController
  Stats = Data.define(:pr_size, :lead_time, :review_load, :reviewer_activity, :cycle_time, :churn, :attribution)

  before_action :require_contributor_metrics, only: :index
  before_action(only: :show) { head :not_found unless sees_person?(params[:login]) }

  helper_method :threshold

  def index
    @filters = Metrics::Filters.from_params(params)
    @medians = Metrics::ContributorMedians.new(**@filters.query_args).call
    @previous_medians = Metrics::ContributorMedians.new(**@filters.previous.query_args).call
    load_cycle_time
    load_size_and_churn
    load_attribution
  end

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

  def load_cycle_time
    cycle = Metrics::CycleTimeBreakdown.new(**@filters.query_args, contributors_only: true)
    @cycle_time = cycle.by_author
    @team_cycle_time = cycle.call
  end

  def load_size_and_churn
    pr_size = Metrics::PrSize.new(**@filters.query_args, contributors_only: true)
    @pr_size = pr_size.by_author(threshold:)
    @team_pr_size = pr_size.call(threshold:)
    churn = Metrics::CodeChurn.new(**@filters.query_args, contributors_only: true)
    @churn = churn.by_author
    @team_churn = churn.call
  end

  def load_attribution
    attribution = Metrics::AttributionShare.new(**@filters.query_args, contributors_only: true)
    @attribution = attribution.by_author
    @team_attribution = attribution.call
    @rules_exist = AttributionRule.exists?
  end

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
