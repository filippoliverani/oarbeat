# frozen_string_literal: true

require 'test_helper'

class MetricsHelperTest < ActionView::TestCase
  test 'durations switch from minutes to hours at 90 minutes and to days at 48 hours' do
    formatted = [format_duration(89), format_duration(90), format_duration(2879), format_duration(2880)]

    assert_equal ['89 min', '2 h', '48 h', '2.0 d'], formatted
  end

  test 'a change with fewer than five samples in either period reads Too few to trend' do
    few_now = change_line(current: 50, previous: 100, sample_size: 4, previous_sample_size: 20, kind: :count, days: 30)
    few_before = change_line(current: 50, previous: 100, sample_size: 20, previous_sample_size: 4, kind: :count,
                             days: 30)

    assert_equal ['Too few to trend', 'Too few to trend'], [few_now, few_before]
  end

  test 'a duration that dropped reads faster and one that rose reads slower' do
    dropped = change_line(current: 82, previous: 100, sample_size: 20, previous_sample_size: 20, kind: :duration,
                          days: 30)
    rose = change_line(current: 118, previous: 100, sample_size: 20, previous_sample_size: 20, kind: :duration,
                       days: 30)

    assert_equal ['18% faster', '18% slower'], [dropped, rose]
  end

  test 'a change within five percent reads Same as prior' do
    line = change_line(current: 104, previous: 100, sample_size: 20, previous_sample_size: 20, kind: :count, days: 30)

    assert_equal 'Same as prior', line
  end

  test 'a rate change is reported in points' do
    line = change_line(current: 4.0, previous: 2.0, sample_size: 20, previous_sample_size: 20, kind: :rate, days: 30)

    assert_equal 'Up 2 points on prior 30 days', line
  end

  test 'a rate change of one point or less reads Same as prior' do
    line = change_line(current: 5.0, previous: 4.0, sample_size: 20, previous_sample_size: 20, kind: :rate, days: 30)

    assert_equal 'Same as prior', line
  end

  test 'a rate that rose from zero is reported in points' do
    line = change_line(current: 25.0, previous: 0.0, sample_size: 30, previous_sample_size: 30, kind: :rate, days: 30)

    assert_equal 'Up 25 points on prior 30 days', line
  end

  test 'a change between two exact readings is stated as their difference, and equal readings read as the same' do
    lines = [
      snapshot_line(190, 186), snapshot_line(181, 186), snapshot_line(186, 186),
      snapshot_line(285, 288, unit: 'h'), snapshot_line(115.3, 114.7),
      snapshot_line(190, 186, sample_size: 2, previous_sample_size: 1), snapshot_line(190, nil)
    ]

    assert_equal ['Up 4 on prior 30 days', 'Down 5 on prior 30 days', 'Same as prior', 'Down 3 h on prior 30 days',
                  'Up 0.6 on prior 30 days', 'Up 4 on prior 30 days', 'No earlier report to compare'], lines
  end

  test 'a change with no period leaves the prior days out, for counts, rates and exact readings' do
    count = change_line(current: 120, previous: 100, sample_size: 20, previous_sample_size: 20, kind: :count, days: nil)
    rate = change_line(current: 4.0, previous: 2.0, sample_size: 20, previous_sample_size: 20, kind: :rate, days: nil)
    snapshot = change_line(current: 190, previous: 186, sample_size: 5, previous_sample_size: 5, kind: :snapshot,
                           days: nil)

    assert_equal ['Up 20%', 'Up 2 points', 'Up 4'], [count, rate, snapshot]
  end

  private

  def snapshot_line(current, previous, unit: nil, sample_size: 5, previous_sample_size: 5)
    change_line(current:, previous:, sample_size:, previous_sample_size:, kind: :snapshot, unit:, days: 30)
  end
end
