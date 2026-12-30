# frozen_string_literal: true

class FlowController < ApplicationController
  REVIEW_QUEUE_LIMIT = 25
  SLOWEST_LIMIT = 10

  def show
    @filters = Metrics::Filters.from_params(params)
    load_cycle_time
    @review_load = review_load
    @previous_review_load = Metrics::ReviewLoad.new(**@filters.previous.query_args).call
    @review_queue = review_queue.order(:opened_at).limit(REVIEW_QUEUE_LIMIT)
    load_merge_frequency
    load_issue_metrics
  end

  private

  def load_cycle_time
    @cycle_time, @previous_cycle_time = [@filters, @filters.previous].map { cycle_time(it) }
    @slowest_pull_requests = slowest_pull_requests(@cycle_time.slowest_stage)
    @annotations = Annotation.in_range(@filters.date_range).load
  end

  def review_load
    metric = Metrics::ReviewLoad.new(**@filters.query_args)
    contributor_metrics? ? metric.with_logins : metric.call
  end

  def load_merge_frequency
    @merge_frequency, @previous_merge_frequency = [@filters, @filters.previous].map do |filters|
      Metrics::MergeFrequency.new(**filters.query_args).call
    end
  end

  def load_issue_metrics
    @unlinked, @previous_unlinked = [@filters, @filters.previous].map { unlinked_pull_requests(it) }
    @bounces, @previous_bounces = [@filters, @filters.previous].map { Metrics::IssueBounces.new(**it.query_args).call }
    @time_in_status = Metrics::TimeInStatus.new(**@filters.query_args).call
  end

  def unlinked_pull_requests(filters)
    Metrics::UnlinkedPullRequests.new(**filters.query_args, pull_requests: PullRequest.by_contributors)
                                 .call(granularity: filters.granularity)
  end

  def cycle_time(filters)
    Metrics::CycleTimeBreakdown.new(**filters.query_args).call(granularity: filters.granularity)
  end

  def slowest_pull_requests(stage)
    return PullRequest.none unless stage

    column = PullRequest::STAGE_COLUMNS.fetch(stage)
    slowest = PullRequest.with_stages.in_repository(@filters.repository)
                         .where(merged_at: @filters.time_range).where.not(column => nil)
    slowest = slowest.where(attribution: @filters.attribution) if @filters.attribution
    slowest.order(column => :desc, id: :desc).limit(SLOWEST_LIMIT)
  end

  def review_queue
    queue = PullRequest.awaiting_review.in_repository(@filters.repository)
    @filters.attribution ? queue.where(attribution: @filters.attribution) : queue
  end
end
