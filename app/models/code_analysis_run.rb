# frozen_string_literal: true

class CodeAnalysisRun < ApplicationRecord
  include RepositoryScoped

  def self.latest_analyzed_at
    maximum(:analyzed_at)
  end
end
