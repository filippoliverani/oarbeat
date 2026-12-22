# frozen_string_literal: true

require 'test_helper'

module Metrics
  class ChangeFailureRateTest < ActiveSupport::TestCase
    test 'a deployment followed by a rollback is failed and the rollback is not' do
      deploy('rel-1', at: Time.utc(2026, 12, 2, 10))
      failed = deploy('rel-2', at: Time.utc(2026, 12, 3, 10))
      deploy('rel-3', at: Time.utc(2026, 12, 3, 11), is_rollback: true)
      deploy('rel-4', at: Time.utc(2026, 12, 9, 10))

      result = change_failure_rate.call

      assert_equal [25.0, 1, 4], [result.rate, result.failed, result.total]
      assert_equal [failed.id], Deployment.failed_ids(range)
    end

    test 'a deployment with a correlated incident is failed' do
      deploy('rel-1', at: Time.utc(2026, 12, 2, 10))
      failed = deploy('rel-2', at: Time.utc(2026, 12, 3, 10))
      Incident.create!(external_id: 'mon-1:cycle-1', triggered_at: Time.utc(2026, 12, 3, 11), deployment: failed)

      result = change_failure_rate.call(granularity: :day)

      assert_equal [50.0, 1, 2], [result.rate, result.failed, result.total]
      assert_equal({ failed: 1, total: 1 }, result.series[Date.new(2026, 12, 3)])
    end

    test 'a deployment with both an incident and a rollback counts once' do
      failed = deploy('rel-1', at: Time.utc(2026, 12, 3, 10))
      deploy('rel-2', at: Time.utc(2026, 12, 3, 11), is_rollback: true)
      Incident.create!(external_id: 'mon-1:cycle-1', triggered_at: Time.utc(2026, 12, 3, 10, 30), deployment: failed)
      Incident.create!(external_id: 'mon-2:cycle-1', triggered_at: Time.utc(2026, 12, 3, 10, 40), deployment: failed)

      result = change_failure_rate.call

      assert_equal [50.0, 1, 2], [result.rate, result.failed, result.total]
    end

    test 'a deployment whose rollback falls after the range end is still failed' do
      failed = deploy('rel-1', at: Time.utc(2026, 12, 10, 23, 50))
      deploy('rel-2', at: Time.utc(2026, 12, 11, 0, 10), is_rollback: true)

      result = change_failure_rate.call

      assert_equal [100.0, 1, 1], [result.rate, result.failed, result.total]
      assert_equal [failed.id], Deployment.failed_ids(range)
    end

    test 'returns nil rate with zero deployments' do
      result = change_failure_rate.call(granularity: :week)

      assert_equal [nil, 0, 0], [result.rate, result.failed, result.total]
      assert_equal [{ failed: 0, total: 0 }], result.series.values.uniq
      assert_equal [Date.new(2026, 11, 30), Date.new(2026, 12, 7)], result.series.keys
    end

    test 'a failure in another repository is left out of the filtered rate' do
      deploy_and_roll_back_shop_around_api

      result = change_failure_rate(repository: 'acme/api').call

      assert_equal [0, 1], [result.failed, result.total]
    end

    test 'a failure in the filtered repository is counted' do
      deploy_and_roll_back_shop_around_api

      result = change_failure_rate(repository: 'acme/shop').call

      assert_equal [1, 2], [result.failed, result.total]
    end

    private

    def deploy_and_roll_back_shop_around_api
      deploy('shop-1', at: Time.utc(2026, 12, 3, 10), repository: 'acme/shop')
      deploy('api-1', at: Time.utc(2026, 12, 3, 10, 30), repository: 'acme/api')
      deploy('shop-2', at: Time.utc(2026, 12, 3, 11), is_rollback: true, repository: 'acme/shop')
    end

    def change_failure_rate(**)
      ChangeFailureRate.new(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 10), **)
    end

    def range
      Time.utc(2026, 12, 1)..Time.utc(2026, 12, 10).end_of_day
    end

    def deploy(external_id, at:, is_rollback: false, **)
      Deployment.create!(external_id:, deployed_at: at, status: 'succeeded', is_rollback:, **)
    end
  end
end
