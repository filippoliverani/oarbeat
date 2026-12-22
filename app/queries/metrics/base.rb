# frozen_string_literal: true

module Metrics
  class Base
    include DateSpan

    protected :days, :time_range

    def self.bucket(time_or_date, granularity)
      date = time_or_date.to_date
      granularity == :week ? date.beginning_of_week(:monday) : date
    end

    def initialize(start_date:, end_date:, attribution: nil, author: nil, contributors_only: false)
      @start_date = start_date
      @end_date = end_date
      @attribution = attribution
      @author = author
      @contributors_only = contributors_only
    end

    protected

    attr_reader :attribution, :author, :contributors_only, :end_date, :start_date

    def scoped_pull_requests
      scope = PullRequest.all
      scope = scope.where(attribution:) if attribution
      scope = scope.where(author:) if author
      scope = scope.by_contributors if contributors_only
      scope
    end

    def scoped_deployments
      Deployment.production_succeeded
    end

    def scoped_reviews
      PrReview.given.where(submitted_at: time_range).merge(scoped_pull_requests)
    end

    def percentile(values, percent)
      return if values.empty?

      sorted = values.sort
      rank = (percent / 100.0) * (sorted.size - 1)
      lower = sorted[rank.floor]
      upper = sorted[rank.ceil]
      lower + ((upper - lower) * (rank - rank.floor))
    end

    def bucket(time, granularity)
      self.class.bucket(time, granularity)
    end

    def buckets(granularity)
      (start_date..end_date).map { bucket(it, granularity) }.uniq
    end
  end
end
