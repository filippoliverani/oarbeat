# frozen_string_literal: true

class FlowController < ApplicationController
  REVIEW_QUEUE_LIMIT = 25

  def show
    @filters = Metrics::Filters.from_params(params)
    @review_load = Metrics::ReviewLoad.new(**@filters.query_args).call(named: contributor_metrics?)
    @previous_review_load = Metrics::ReviewLoad.new(**@filters.previous.query_args).call
    @review_queue = review_queue.order(:opened_at).limit(REVIEW_QUEUE_LIMIT)
  end

  private

  def review_queue
    queue = PullRequest.awaiting_review
    @filters.attribution ? queue.where(attribution: @filters.attribution) : queue
  end
end
