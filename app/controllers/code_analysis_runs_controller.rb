# frozen_string_literal: true

class CodeAnalysisRunsController < ApplicationController
  def index
    @filters = Metrics::Filters.from_params(params)
    @pagy, @runs = pagy(:offset, listed_runs.order(analyzed_at: :desc, id: :desc), limit: 50)
    @pull_requests = PullRequest.where(merge_commit_sha: @runs.map(&:commit_sha)).index_by(&:merge_commit_sha)
  end

  private

  def listed_runs
    CodeAnalysisRun.tracked.with_smells_change.where(analyzed_at: @filters.time_range)
  end
end
