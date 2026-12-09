# frozen_string_literal: true

require 'test_helper'

class MarkersHelperTest < ActionView::TestCase
  test 'an event is placed on the bucket that holds its date and two events in one week share one line' do
    events = three_events_in_two_weeks

    markers = chart_markers(events, weeks, :week, scale: :category)

    assert_equal({ 'event0' => marker(1), 'event1' => marker(2) }, markers)
  end

  test 'on a time scale an event is placed at its bucket\'s date' do
    events = three_events_in_two_weeks

    markers = chart_markers(events, weeks, :week, scale: :time)

    assert_equal({ 'event0' => marker('2026-11-09'), 'event1' => marker('2026-11-16') }, markers)
  end

  private

  def weeks
    [Date.new(2026, 11, 2), Date.new(2026, 11, 9), Date.new(2026, 11, 16)]
  end

  def three_events_in_two_weeks
    [event('2026-11-11', 'Feature freeze'), event('2026-11-13', 'Pricing launch'), event('2026-11-17', 'Retro')]
  end

  def event(date, label)
    Annotation.new(occurred_on: Date.iso8601(date), label:)
  end

  def marker(value)
    { type: 'line', scaleID: 'x', value: }
  end
end
