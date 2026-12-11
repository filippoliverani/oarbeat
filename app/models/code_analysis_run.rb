# frozen_string_literal: true

class CodeAnalysisRun < ApplicationRecord
  include RepositoryScoped

  SMELLS_CHANGE = 'smells_count - LAG(smells_count) OVER (PARTITION BY repository ORDER BY analyzed_at, id) ' \
                  'AS smells_change'

  def self.latest_analyzed_at
    maximum(:analyzed_at)
  end

  def self.with_smells_change
    from(select('code_analysis_runs.*', Arel.sql(SMELLS_CHANGE)), :code_analysis_runs)
  end
end
