# frozen_string_literal: true

class PeopleController < ApplicationController # rubocop:disable Metrics/ClassLength -- the People table's sort columns sit beside the loaders whose results they read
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
    load_sort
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
    cycle = Metrics::CycleTimeBreakdown.new(**contributor_query_args(@filters))
    @cycle_time = cycle.by_author
    @team_cycle_time = cycle.call
  end

  def load_size_and_churn
    pr_size = Metrics::PrSize.new(**contributor_query_args(@filters))
    @pr_size = pr_size.by_author(threshold:)
    @team_pr_size = pr_size.call(threshold:)
    churn = Metrics::CodeChurn.new(**contributor_query_args(@filters))
    @churn = churn.by_author
    @team_churn = churn.call
  end

  def load_attribution
    attribution = Metrics::AttributionShare.new(**contributor_query_args(@filters))
    @attribution = attribution.by_author
    @team_attribution = attribution.call
    @rules_exist = AttributionRule.exists?
  end

  def sort_columns
    [ListSort::Column.new(key: 'person', label: 'Person', kind: :name, value: :downcase.to_proc),
     *count_columns, *stage_columns, *size_and_churn_columns]
  end

  def count_columns
    [ListSort::Column.new(key: 'merged', label: 'PRs merged', kind: :count,
                          value: ->(login) { @medians.merged_by_author.fetch(login, 0) }),
     ListSort::Column.new(key: 'reviews', label: 'Reviews given', kind: :count,
                          value: ->(login) { @medians.reviews_by_reviewer.fetch(login, 0) })]
  end

  def stage_columns
    Metrics::CycleTimeBreakdown::STAGES.map { stage_column(it) }
  end

  def stage_column(stage)
    ListSort::Column.new(key: stage, label: t("stages.#{stage}"), kind: :duration,
                         value: ->(login) { @cycle_time[login]&.public_send(:"#{stage}_hours") },
                         few: too_few_in(@cycle_time))
  end

  def size_and_churn_columns
    [ListSort::Column.new(key: 'pr_size', label: 'PR size', kind: :size,
                          value: ->(login) { @pr_size[login]&.median_loc }, few: too_few_in(@pr_size)),
     ListSort::Column.new(key: 'churn', label: '14-day churn', kind: :score,
                          value: ->(login) { @churn[login]&.churn_percent }, few: too_few_in(@churn))]
  end

  def too_few_in(results) = ->(login) { helpers.too_few?(results.fetch(login).count) }

  def load_sort
    @sort = ListSort.from_params(params, columns: sort_columns, default: 'person')
    @logins = @sort.sort(@medians.logins)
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
    Stats.new(**authored_stats(**contributor_query_args(filters), author: login),
              reviewer_activity: Metrics::ReviewerActivity.new(**filters.query_args, reviewer: login).call)
  end

  def contributor_query_args(filters)
    { **filters.query_args, pull_requests: PullRequest.by_contributors }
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
