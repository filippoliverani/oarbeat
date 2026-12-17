# frozen_string_literal: true

require 'test_helper'

class DoraLevelTest < ActiveSupport::TestCase
  test 'deploys: more than one a day is Elite, one a day to one a week High, down to one a month Medium, fewer Low' do
    levels = [0.5, 1.0, 7.0, 7.5, 30.0, 31.0].map { DoraLevel.for(:deploys, it) }

    assert_equal %w[Elite High High Medium Medium Low], levels
  end

  test 'lead time: under a day is Elite, under a week High, under a month Medium, longer Low' do
    levels = [23.9, 24.0, 167.9, 168.0, 719.9, 720.0].map { DoraLevel.for(:lead_time, it) }

    assert_equal %w[Elite High High Medium Medium Low], levels
  end

  test 'change failure rate: up to 5% is Elite, up to 10% High, up to 15% Medium, over Low' do
    levels = [5.0, 5.1, 10.0, 10.1, 15.0, 15.1].map { DoraLevel.for(:change_failure_rate, it) }

    assert_equal %w[Elite High High Medium Medium Low], levels
  end

  test 'time to restore: under an hour is Elite, under a day High, under a week Medium, longer Low' do
    levels = [59.0, 60.0, 1439.0, 1440.0, 10_079.0, 10_080.0].map { DoraLevel.for(:time_to_restore, it) }

    assert_equal %w[Elite High High Medium Medium Low], levels
  end

  test 'no value has no level' do
    assert_nil DoraLevel.for(:lead_time, nil)
  end
end
