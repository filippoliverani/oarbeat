# frozen_string_literal: true

class InProgressController < ApplicationController
  helper_method :assignee, :stale?

  before_action { head :not_found unless assignee.nil? || sees_person?(assignee) }

  def show
    @filters = Metrics::Filters.from_params(params)
    stale_after = ProviderConnection.stale_after
    @stale_days = stale_after.in_days.to_i
    @work = WorkInProgress.new(stale_after:, assignee_login: assignee).call
    @issues = stale? ? @work.issues.select(&:stale) : @work.issues
    @largest = largest_pull_requests
  end

  private

  def largest_pull_requests
    rows = @work.issues.flat_map(&:pull_requests) + @work.other_pull_requests
    hotspot_paths = Metrics::Hotspots.new(**@filters.query_args).top_paths
    WorkInProgress::LargestPullRequests.new(rows, hotspot_paths:).call
  end

  def assignee
    params[:assignee].presence if params[:assignee].is_a?(String)
  end

  def stale?
    params[:stale] == 'true'
  end
end
