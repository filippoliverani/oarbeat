# frozen_string_literal: true

require 'test_helper'

module Metrics
  class FiltersTest < ActiveSupport::TestCase
    test 'defaults to the last 30 days ending today' do
      filters = Filters.from_params({}, today: Date.new(2026, 12, 3))

      assert_equal [Date.new(2026, 11, 4), Date.new(2026, 12, 3), '30d'],
                   [filters.start_date, filters.end_date, filters.preset]
    end

    test 'an unparseable custom date falls back to the last 30 days' do
      params = { range: 'custom', start_date: '2026-13-45', end_date: '2026-12-01' }

      filters = Filters.from_params(params, today: Date.new(2026, 12, 3))

      assert_equal [Date.new(2026, 11, 4), Date.new(2026, 12, 3), '30d'],
                   [filters.start_date, filters.end_date, filters.preset]
    end

    test 'a custom range longer than two years keeps its end date and starts two years before it' do
      params = { range: 'custom', start_date: '0001-01-01', end_date: '2026-12-01' }

      filters = Filters.from_params(params, today: Date.new(2026, 12, 3))

      assert_equal [Date.new(2024, 12, 2), Date.new(2026, 12, 1), 'custom'],
                   [filters.start_date, filters.end_date, filters.preset]
    end

    test 'the previous period has the same length and ends the day before the range starts' do
      filters = Filters.from_params({ range: '30d' }, today: Date.new(2026, 12, 3))

      previous = filters.previous

      assert_equal [Date.new(2026, 10, 5), Date.new(2026, 11, 3)], [previous.start_date, previous.end_date]
    end

    test 'an unknown attribution value is dropped' do
      unknown = Filters.from_params({ attribution: 'robot' })
      known = Filters.from_params({ attribution: 'agent' })

      assert_nil unknown.attribution
      assert_equal 'agent', known.attribution
    end

    test 'a tracked repository is kept in the filter and in links' do
      track_two_repositories

      filters = Filters.from_params({ repository: 'acme/api' })

      assert_equal 'acme/api', filters.repository
      assert_equal({ range: '30d', repository: 'acme/api' }, filters.to_query)
    end

    test 'an unknown repository is dropped' do
      track_two_repositories

      filters = Filters.from_params({ repository: 'evil/x' })

      assert_equal({ range: '30d' }, filters.to_query)
    end

    private

    def track_two_repositories
      ProviderConnection.create!(provider: 'github', settings: { 'repo' => 'acme/shop, acme/api' })
    end
  end
end
