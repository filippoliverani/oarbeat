# frozen_string_literal: true

require 'test_helper'

module Metrics
  class DeploymentReworkRateTest < ActiveSupport::TestCase
    test "a deploy made between an incident's trigger and its resolution counts as rework" do
      deploy('rel-1', at: Time.utc(2026, 12, 2, 10))
      during = deploy('rel-2', at: Time.utc(2026, 12, 3, 12))
      deploy('rel-3', at: Time.utc(2026, 12, 5, 10))
      deploy('rel-4', at: Time.utc(2026, 12, 8, 10))
      incident(triggered_at: Time.utc(2026, 12, 3, 11), resolved_at: Time.utc(2026, 12, 3, 13))

      result = rework_rate.call(granularity: :day)

      assert_equal [25.0, 1, 4], [result.rate, result.rework, result.total]
      assert_equal({ rework: 1, total: 1 }, result.series[Date.new(2026, 12, 3)])
      assert_equal [during.id], Deployment.rework_ids(Time.utc(2026, 12, 1)..Time.utc(2026, 12, 10).end_of_day)
    end

    test 'a deploy made while an incident is still open counts as rework' do
      deploy('rel-1', at: Time.utc(2026, 12, 2, 10))
      deploy('rel-2', at: Time.utc(2026, 12, 6, 10))
      incident(triggered_at: Time.utc(2026, 12, 4, 9), resolved_at: nil)

      result = rework_rate.call

      assert_equal [50.0, 1, 2], [result.rate, result.rework, result.total]
    end

    test 'a deploy before the trigger or at the moment of resolution does not count' do
      deploy('rel-1', at: Time.utc(2026, 12, 3, 10, 59))
      deploy('rel-2', at: Time.utc(2026, 12, 3, 11))
      deploy('rel-3', at: Time.utc(2026, 12, 3, 13))
      incident(triggered_at: Time.utc(2026, 12, 3, 11), resolved_at: Time.utc(2026, 12, 3, 13))

      result = rework_rate.call

      # only the deploy at the exact trigger time counts
      assert_equal [1, 3], [result.rework, result.total]
    end

    test 'under a repository, only incidents linked to its own deploys make rework' do
      shop = deploy('rel-1', at: Time.utc(2026, 12, 3, 10), repository: 'acme/shop')
      deploy('rel-2', at: Time.utc(2026, 12, 3, 12), repository: 'acme/shop')
      deploy('rel-3', at: Time.utc(2026, 12, 3, 12), repository: 'acme/api')
      incident(triggered_at: Time.utc(2026, 12, 3, 11), resolved_at: Time.utc(2026, 12, 3, 13), deployment: shop)

      rework = ['acme/shop', 'acme/api', nil].map { rework_rate(repository: it).call.rework }

      assert_equal [1, 0, 2], rework
    end

    test 'returns nil rate with zero deploys' do
      result = rework_rate.call(granularity: :week)

      assert_equal [nil, 0, 0], [result.rate, result.rework, result.total]
      assert_equal [{ rework: 0, total: 0 }], result.series.values.uniq
    end

    private

    def rework_rate(**)
      DeploymentReworkRate.new(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 10), **)
    end

    def deploy(external_id, at:, **)
      Deployment.create!(external_id:, deployed_at: at, status: 'succeeded', **)
    end

    def incident(triggered_at:, resolved_at:, **)
      Incident.create!(external_id: "mon-1:#{triggered_at.to_i}", triggered_at:, resolved_at:, **)
    end
  end
end
