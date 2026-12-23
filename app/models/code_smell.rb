# frozen_string_literal: true

class CodeSmell < ApplicationRecord
  belongs_to :code_analysis_run

  scope :listed, lambda { |repository|
    joins(:code_analysis_run).merge(CodeAnalysisRun.tracked.in_repository(repository))
  }

  def self.repositories
    joins(:code_analysis_run).distinct.pluck('code_analysis_runs.repository')
  end
end
