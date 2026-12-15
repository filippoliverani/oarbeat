# frozen_string_literal: true

module Home
  class ReadingsController < ApplicationController
    def show
      @filters = Metrics::Filters.from_params(params)
      return redirect_to(root_path(@filters.to_query)) unless turbo_frame_request?

      @beat_strip = Metrics::BeatStrip.new(**@filters.query_args).call
      @annotations = Annotation.in_range(@filters.date_range).load
      load_readings
    end

    private

    def range_path(range) = root_path(range:)

    def load_readings
      @deploys, @previous_deploys = both_periods { deployment_frequency(it) }
      @lead_time, @previous_lead_time = both_periods { lead_time(it) }
      @change_failure_rate, @previous_change_failure_rate = both_periods { change_failure_rate(it) }
      @time_to_restore, @previous_time_to_restore = both_periods { time_to_restore(it) }
    end

    def both_periods(&) = [@filters, @filters.previous].map(&)

    def deployment_frequency(filters)
      Metrics::DeploymentFrequency.new(**filters.query_args).call(granularity: filters.granularity)
    end

    def lead_time(filters)
      Metrics::LeadTimeForChanges.new(**filters.query_args).call(granularity: filters.granularity)
    end

    def change_failure_rate(filters)
      Metrics::ChangeFailureRate.new(**filters.query_args).call(granularity: filters.granularity)
    end

    def time_to_restore(filters)
      Metrics::TimeToRestore.new(**filters.query_args).call
    end
  end
end
