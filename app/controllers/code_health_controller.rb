# frozen_string_literal: true

class CodeHealthController < ApplicationController
  def show
    @filters = Metrics::Filters.from_params(params)
    @threshold = ProviderConnection.pr_size_threshold
    @pr_size, @previous_pr_size = [@filters, @filters.previous].map do |filters|
      Metrics::PrSize.new(**filters.query_args).call(threshold: @threshold)
    end
  end
end
