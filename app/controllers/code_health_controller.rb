# frozen_string_literal: true

class CodeHealthController < ApplicationController
  def show
    @filters = Metrics::Filters.from_params(params)
    @threshold = ProviderConnection.for('github').setting('pr_size_loc_threshold', 400).to_i
    @pr_size, @previous_pr_size = [@filters, @filters.previous].map do |filters|
      Metrics::PrSize.new(**filters.query_args).call(threshold: @threshold)
    end
  end
end
