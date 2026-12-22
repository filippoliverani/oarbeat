# frozen_string_literal: true

require 'test_helper'

module Metrics
  class DeploymentFrequencyTest < ActiveSupport::TestCase
    test 'counts succeeded production deployments per day and fills empty days with zero' do
      deploy('rel-1', at: Time.utc(2026, 12, 1, 9))
      deploy('rel-2', at: Time.utc(2026, 12, 1, 17))
      deploy('rel-3', at: Time.utc(2026, 12, 3, 23, 59))

      result = frequency(Date.new(2026, 12, 1), Date.new(2026, 12, 7)).call

      # 3 deploys over 7 days: 3 / (7 / 7.0) = 3.0 a week, one every 7 / 3.0 days
      assert_equal [3, 3.0, 7 / 3.0], [result.total, result.per_week, result.days_per_deploy]
      assert_equal({ Date.new(2026, 12, 1) => 2, Date.new(2026, 12, 2) => 0, Date.new(2026, 12, 3) => 1,
                     Date.new(2026, 12, 4) => 0, Date.new(2026, 12, 5) => 0, Date.new(2026, 12, 6) => 0,
                     Date.new(2026, 12, 7) => 0 }, result.series)
    end

    test 'ignores failed and non-production deployments' do
      deploy('rel-ok', at: Time.utc(2026, 12, 2, 10))
      deploy('rel-failed', at: Time.utc(2026, 12, 2, 11), status: 'failed')
      deploy('rel-staging', at: Time.utc(2026, 12, 2, 12), environment: 'staging')

      result = frequency(Date.new(2026, 12, 1), Date.new(2026, 12, 7)).call

      assert_equal 1, result.total
    end

    test 'returns zero with no deployments' do
      result = frequency(Date.new(2026, 12, 1), Date.new(2026, 12, 14)).call(granularity: :week)

      assert_equal [0, 0.0, nil,
                    { Date.new(2026, 11, 30) => 0, Date.new(2026, 12, 7) => 0, Date.new(2026, 12, 14) => 0 }],
                   [result.total, result.per_week, result.days_per_deploy, result.series]
    end

    test 'counts a deploy on the day it happened in the configured time zone' do
      Time.use_zone('America/Los_Angeles') do
        deploy('rel-1', at: Time.utc(2026, 12, 2, 3))

        result = frequency(Date.new(2026, 12, 1), Date.new(2026, 12, 2)).call(granularity: :day)

        assert_equal({ Date.new(2026, 12, 1) => 1, Date.new(2026, 12, 2) => 0 }, result.series)
      end
    end

    test 'counts only the deploys of the filtered repository' do
      deploy('api-1', at: Time.utc(2026, 12, 2, 10), repository: 'acme/api')
      deploy('api-2', at: Time.utc(2026, 12, 3, 10), repository: 'acme/api')
      deploy('shop-1', at: Time.utc(2026, 12, 3, 11), repository: 'acme/shop')

      result = frequency(Date.new(2026, 12, 1), Date.new(2026, 12, 7), repository: 'acme/api').call

      assert_equal 2, result.total
    end

    private

    def frequency(start_date, end_date, **)
      DeploymentFrequency.new(start_date:, end_date:, **)
    end

    def deploy(external_id, at:, status: 'succeeded', environment: 'production', **)
      Deployment.create!(external_id:, deployed_at: at, status:, environment:, **)
    end
  end
end
