# frozen_string_literal: true

class PullRequestsController < ApplicationController
  LOC_SQL = 'COALESCE(pull_requests.additions, 0) + COALESCE(pull_requests.deletions, 0)'

  helper_method :deployed?, :reviewed?, :author, :path, :reviewer, :stage

  before_action do
    head :not_found unless [params[:author], params[:reviewer]].compact_blank.all? { |login| sees_person?(login) }
  end

  def index
    @filters = Metrics::Filters.from_params(params)
    @sort = ListSort.from_params(params, columns: sort_columns, default: stage_column&.key || 'merged_at')
    @pagy, @pull_requests = pagy(:offset, @sort.apply(pull_requests), limit: 50)
  end

  private

  def pull_requests # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity -- one line per list filter
    relation = base_relation
    relation = relation.where(attribution: @filters.attribution) if @filters.attribution
    relation = relation.in_repository(@filters.repository)
    relation = relation.where(author:) if author
    relation = relation.where(id: reviewed_by_reviewer) if reviewer
    relation = relation.where("#{LOC_SQL} > ?", over_loc) if over_loc
    relation = relation.where(id: touching_path) if path
    relation = relation.by_contributors if params[:contributors] == 'true'
    relation = relation.without_issue.by_contributors if params[:no_issue] == 'true'
    relation
  end

  def base_relation
    return stage_relation if stage
    return PullRequest.awaiting_review if params[:awaiting_review] == 'true'
    return PullRequest.reviewed.where(opened_at: range) if reviewed?
    return PullRequest.where(opened_at: range) if opened?
    return PullRequest.all if reviewer

    merged_relation
  end

  def merged_relation
    return PullRequest.undeployed.where(merged_at: range) if params[:deployed] == 'false'

    deployed? ? deployed_in_range : PullRequest.merged.where(merged_at: range).merge(churn_window)
  end

  def churn_window = params[:past_churn_window] == 'true' ? PullRequest.past_churn_window : PullRequest.all

  def stage_relation
    PullRequest.with_stages(for_author: author).where(merged_at: range)
               .where.not(PullRequest::STAGE_COLUMNS.fetch(stage) => nil)
  end

  def reviewed_by_reviewer
    PrReview.given.where(reviewer:, submitted_at: range).select(:pull_request_id)
  end

  def touching_path
    PullRequestFile.where(path:).select(:pull_request_id)
  end

  def deployed_in_range
    PullRequest.merged.deployed.where('shipped.deployed_at BETWEEN ? AND ?', range.begin, range.end)
  end

  def range
    @filters.time_range
  end

  def author
    string_param(:author)
  end

  def reviewer
    string_param(:reviewer)
  end

  def path
    string_param(:path)
  end

  def string_param(key)
    params[key].presence if params[key].is_a?(String)
  end

  def stage
    params[:stage] if PullRequest::STAGE_COLUMNS.key?(params[:stage])
  end

  def opened?
    params[:opened] == 'true'
  end

  def over_loc
    Integer(params[:over_loc], exception: false)
  end

  def deployed?
    params[:deployed] == 'true' && params[:awaiting_review] != 'true' && !reviewed? && !opened? && !reviewer && !stage
  end

  def reviewed?
    params[:reviewed] == 'true' && params[:awaiting_review] != 'true' && !stage
  end

  def sort_columns
    columns = [
      ListSort::Column.new('loc', 'Lines', LOC_SQL, :count),
      ListSort::Column.new('opened_at', 'Opened', 'pull_requests.opened_at', :time),
      ListSort::Column.new('merged_at', 'Merged', 'pull_requests.merged_at', :time)
    ]
    columns << ListSort::Column.new('lead_time', 'Lead time', 'lead_time_hours', :duration) if deployed?
    columns << first_review_column if reviewed?
    [*columns, stage_column].compact
  end

  def first_review_column
    ListSort::Column.new('first_review', 'First review', 'pull_requests.first_reviewed_at - pull_requests.opened_at',
                         :duration)
  end

  def stage_column
    return unless stage

    ListSort::Column.new('stage', "#{stage.capitalize} time", PullRequest::STAGE_COLUMNS.fetch(stage), :duration)
  end
end
