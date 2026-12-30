# frozen_string_literal: true

module Metrics
  class Base
    include DateSpan

    protected :days, :time_range

    BUCKET_DATES = { day: ->(date) { date..date }, week: ->(date) { date.all_week(:monday) } }.freeze

    def self.bucket_dates(date, granularity)
      BUCKET_DATES.fetch(granularity).call(date)
    end

    def self.bucket(time_or_date, granularity)
      bucket_dates(time_or_date.in_time_zone.to_date, granularity).begin
    end

    def initialize(start_date:, end_date:, attribution: nil, author: nil, repository: nil, # rubocop:disable Metrics/ParameterLists -- one keyword per filter
                   pull_requests: PullRequest.all)
      @start_date = start_date
      @end_date = end_date
      @attribution = attribution
      @author = author
      @repository = repository
      @pull_requests = pull_requests
    end

    protected

    attr_reader :attribution, :author, :end_date, :pull_requests, :repository, :start_date

    def scoped_pull_requests
      scope = pull_requests.in_repository(repository)
      scope = scope.where(attribution:) if attribution
      scope = scope.where(author:) if author
      scope
    end

    def scoped_deployments
      Deployment.production_succeeded.in_repository(repository)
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
