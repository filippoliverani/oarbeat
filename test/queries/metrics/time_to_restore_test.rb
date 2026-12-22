# frozen_string_literal: true

require 'test_helper'

module Metrics
  class TimeToRestoreTest < ActiveSupport::TestCase
    test 'reports the median recovery time of resolved incidents' do
      incident('mon-1:a', triggered_at: Time.utc(2026, 12, 2, 10), resolved_at: Time.utc(2026, 12, 2, 10, 30))
      incident('mon-1:b', triggered_at: Time.utc(2026, 12, 4, 10), resolved_at: Time.utc(2026, 12, 4, 11))
      incident('mon-2:a', triggered_at: Time.utc(2026, 12, 3, 10), resolved_at: Time.utc(2026, 12, 3, 14))
      incident('mon-2:b', triggered_at: Time.utc(2026, 11, 20, 10), resolved_at: Time.utc(2026, 11, 20, 18))

      result = time_to_restore.call

      # 30, 240 and 60 minutes in range: the median is 60
      assert_equal [60.0, 3], [result.p50_minutes, result.count]
      assert_equal [30.0, 240.0, 60.0], result.incidents.map(&:minutes)
    end

    test 'counts unresolved incidents as open and leaves them out of the median' do
      incident('mon-1:a', triggered_at: Time.utc(2026, 12, 2, 10), resolved_at: Time.utc(2026, 12, 2, 10, 45))
      incident('mon-1:b', triggered_at: Time.utc(2026, 12, 4, 10), resolved_at: nil)
      Incident.create!(external_id: 'mon-3:recovered-only', resolved_at: Time.utc(2026, 12, 5, 10))

      result = time_to_restore.call

      assert_equal [45.0, 1, 1], [result.p50_minutes, result.count, result.open_count]
    end

    test 'returns nil with no incidents' do
      result = time_to_restore.call

      assert_equal [nil, 0, 0, []], [result.p50_minutes, result.count, result.open_count, result.incidents]
    end

    test 'an incident counts for the repository of the deploy it is linked to' do
      deployment = Deployment.create!(external_id: 'rel-1', deployed_at: Time.utc(2026, 12, 2, 9),
                                      status: 'succeeded', repository: 'acme/api')
      incident('mon-1:a', triggered_at: Time.utc(2026, 12, 2, 10), resolved_at: Time.utc(2026, 12, 2, 11), deployment:)
      incident('mon-2:a', triggered_at: Time.utc(2026, 12, 3, 10), resolved_at: Time.utc(2026, 12, 3, 11))

      counts = ['acme/api', nil].map { time_to_restore(repository: it).call.count }

      assert_equal [1, 2], counts
    end

    private

    def time_to_restore(**)
      TimeToRestore.new(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 10), **)
    end

    def incident(external_id, triggered_at:, resolved_at:, **)
      Incident.create!(external_id:, monitor_name: "Monitor #{external_id}", triggered_at:, resolved_at:, **)
    end
  end
end
