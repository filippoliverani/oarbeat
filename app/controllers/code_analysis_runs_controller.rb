# frozen_string_literal: true

class CodeAnalysisRunsController < ApplicationController
  SORT_COLUMNS = [
    ListSort::Column.new('analyzed_at', 'Analyzed', 'code_analysis_runs.analyzed_at', :time),
    ListSort::Column.new('smells', 'Smells', 'code_analysis_runs.smells_count', :count),
    ListSort::Column.new('change', 'Change', 'code_analysis_runs.smells_change', :count),
    ListSort::Column.new('duplication', 'Duplication', 'code_analysis_runs.duplication_smells_count', :count),
    ListSort::Column.new('debt', 'Technical debt', 'code_analysis_runs.debt_minutes', :duration),
    ListSort::Column.new('complexity', 'Complexity per 1,000 lines',
                         'code_analysis_runs.complexity * 1000.0 / NULLIF(code_analysis_runs.lines, 0)', :score),
    ListSort::Column.new('files', 'Files', 'code_analysis_runs.files_count', :count)
  ].freeze

  def index
    @filters = Metrics::Filters.from_params(params)
    @sort = ListSort.from_params(params, columns: SORT_COLUMNS, default: 'analyzed_at')
    @pagy, @runs = pagy(:offset, @sort.apply(listed_runs), limit: 50)
    @pull_requests = PullRequest.where(merge_commit_sha: @runs.map(&:commit_sha)).index_by(&:merge_commit_sha)
  end

  private

  def listed_runs
    CodeAnalysisRun.tracked.in_repository(@filters.repository).with_smells_change
                   .where(analyzed_at: @filters.time_range)
  end
end
