# frozen_string_literal: true

class PullRequestsController < ApplicationController
  LOC_SQL = 'COALESCE(pull_requests.additions, 0) + COALESCE(pull_requests.deletions, 0)'

  helper_method :sort_key, :sort_direction, :deployed?, :reviewed?

  def index
    @filters = Metrics::Filters.from_params(params)
    @pagy, @pull_requests = pagy(:offset, pull_requests.order(sort_order).order(id: :desc), limit: 50)
  end

  private

  def pull_requests
    relation = base_relation
    relation = relation.where(attribution: @filters.attribution) if @filters.attribution
    relation = relation.where("#{LOC_SQL} > ?", over_loc) if over_loc
    relation
  end

  def base_relation
    return PullRequest.awaiting_review if params[:awaiting_review] == 'true'
    return PullRequest.reviewed.where(opened_at: range) if reviewed?

    merged_relation
  end

  def merged_relation
    return PullRequest.undeployed.where(merged_at: range) if params[:deployed] == 'false'

    deployed? ? deployed_in_range : PullRequest.merged.where(merged_at: range)
  end

  def deployed_in_range
    PullRequest.merged.deployed.where('shipped.deployed_at BETWEEN ? AND ?', range.begin, range.end)
  end

  def range
    @filters.time_range
  end

  def over_loc
    Integer(params[:over_loc], exception: false)
  end

  def deployed?
    params[:deployed] == 'true' && params[:awaiting_review] != 'true' && !reviewed?
  end

  def reviewed?
    params[:reviewed] == 'true' && params[:awaiting_review] != 'true'
  end

  def sort_key
    key = params[:sort]
    return 'merged_at' unless %w[loc opened_at lead_time first_review].include?(key)
    return 'merged_at' if key == 'lead_time' && !deployed?
    return 'merged_at' if key == 'first_review' && !reviewed?

    key
  end

  def sort_direction
    params[:dir] == 'asc' ? 'asc' : 'desc'
  end

  def sort_order
    sort = Arel.sql(sort_sql(sort_key))
    sort_direction == 'asc' ? sort.asc : sort.desc
  end

  def sort_sql(key)
    case key
    when 'loc' then LOC_SQL
    when 'opened_at' then 'pull_requests.opened_at'
    when 'lead_time' then 'lead_time_hours'
    when 'first_review' then 'pull_requests.first_reviewed_at - pull_requests.opened_at'
    else 'pull_requests.merged_at'
    end
  end
end
