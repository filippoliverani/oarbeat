# frozen_string_literal: true

require 'test_helper'

class MetricsHelperTest < ActionView::TestCase
  test 'durations switch from minutes to hours at 90 minutes and to days at 48 hours' do
    formatted = [format_duration(89), format_duration(90), format_duration(2879), format_duration(2880)]

    assert_equal ['89 min', '2 h', '48 h', '2.0 d'], formatted
  end

  test 'a change with fewer than five samples in either period reads Too few to trend' do
    few_now = change_line(current: 50, previous: 100, n: 4, previous_n: 20, kind: :count, days: 30)
    few_before = change_line(current: 50, previous: 100, n: 20, previous_n: 4, kind: :count, days: 30)

    assert_equal ['Too few to trend', 'Too few to trend'], [few_now, few_before]
  end

  test 'a duration that dropped reads faster and one that rose reads slower' do
    dropped = change_line(current: 82, previous: 100, n: 20, previous_n: 20, kind: :duration, days: 30)
    rose = change_line(current: 118, previous: 100, n: 20, previous_n: 20, kind: :duration, days: 30)

    assert_equal ['18% faster', '18% slower'], [dropped, rose]
  end

  test 'a change within five percent reads Same as prior' do
    line = change_line(current: 104, previous: 100, n: 20, previous_n: 20, kind: :count, days: 30)

    assert_equal 'Same as prior', line
  end

  test 'a rate change is reported in points' do
    line = change_line(current: 4.0, previous: 2.0, n: 20, previous_n: 20, kind: :rate, days: 30)

    assert_equal 'Up 2 points on prior 30 days', line
  end

  test 'a rate that rose from zero is reported in points' do
    line = change_line(current: 25.0, previous: 0.0, n: 30, previous_n: 30, kind: :rate, days: 30)

    assert_equal 'Up 25 points on prior 30 days', line
  end
end
