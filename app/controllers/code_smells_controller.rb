# frozen_string_literal: true

class CodeSmellsController < ApplicationController
  SORT_COLUMNS = [
    ListSort::Column.new('debt', 'Technical debt', 'code_smells.debt_minutes', :duration),
    ListSort::Column.new('file', 'File', 'code_smells.path', :name),
    ListSort::Column.new('kind', 'Kind', 'code_smells.category', :name),
    ListSort::Column.new('rule', 'Rule', 'code_smells.rule', :name)
  ].freeze

  def index
    @filters = Metrics::Filters.from_params(params)
    @path = params[:path].presence
    @sort = ListSort.from_params(params, columns: SORT_COLUMNS, default: 'debt')
    @pagy, @smells = pagy(:offset, @sort.apply(listed_smells.preload(:code_analysis_run)), limit: 50)
    @reports = CodeAnalysisRun.where(id: listed_smells.select(:code_analysis_run_id)).order(:repository)
  end

  private

  def listed_smells
    smells = CodeSmell.listed(@filters.repository)
    @path ? smells.where(path: @path) : smells
  end
end
