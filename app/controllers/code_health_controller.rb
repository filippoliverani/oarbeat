# frozen_string_literal: true

class CodeHealthController < ApplicationController
  def show # rubocop:disable Metrics/AbcSize -- one line per Code health section
    @filters = Metrics::Filters.from_params(params)
    @threshold = ProviderConnection.pr_size_threshold
    @pr_size, @previous_pr_size = both_periods { Metrics::PrSize.new(**it.query_args).call(threshold: @threshold) }
    @churn, @previous_churn = both_periods { Metrics::CodeChurn.new(**it.query_args).call }
    load_code_analysis
    load_attribution
    @hotspots = Metrics::Hotspots.new(**@filters.query_args).call
    @annotations = Annotation.in_range(@filters.date_range).load
  end

  private

  def load_code_analysis
    @code_analysis, @previous_code_analysis = both_periods do |filters|
      Metrics::CodeAnalysisTotals.new(**filters.query_args).call(granularity: @filters.granularity)
    end
    @listed_smells = CodeSmell.listed(@filters.repository).count
  end

  def load_attribution
    @attribution = Metrics::AttributionShare.new(**@filters.query_args).call(granularity: @filters.granularity)
    @rules_exist = AttributionRule.exists?
  end

  def both_periods(&)
    [@filters, @filters.previous].map(&)
  end
end
