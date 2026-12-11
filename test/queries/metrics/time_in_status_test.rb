# frozen_string_literal: true

require 'test_helper'

module Metrics
  class TimeInStatusTest < ActiveSupport::TestCase
    test "an issue's time in a status runs from entering it to the next status change" do
      completed('OAR-1', [['To Do', Time.utc(2026, 12, 2, 9)], ['In Progress', Time.utc(2026, 12, 2, 10)],
                          ['Done', Time.utc(2026, 12, 3, 10)]])

      result = time_in_status.call

      assert_equal 1, result.count
      assert_equal([['To Do', 1.0, 1], ['In Progress', 24.0, 1]],
                   result.statuses.map { [it.name, it.median_hours, it.count] })
    end

    test 'two visits to the same status add up for that issue' do
      completed('OAR-1', [['In Progress', Time.utc(2026, 12, 2, 9)], ['In Review', Time.utc(2026, 12, 2, 11)],
                          ['In Progress', Time.utc(2026, 12, 2, 12)], ['Done', Time.utc(2026, 12, 2, 15)]])

      result = time_in_status.call

      assert_equal([['In Progress', 5.0, 1], ['In Review', 1.0, 1]],
                   result.statuses.map { [it.name, it.median_hours, it.count] })
    end

    test 'the median is taken across the issues that visited the status' do
      completed('OAR-1', [['In Progress', Time.utc(2026, 12, 2, 9)], ['In Review', Time.utc(2026, 12, 2, 10)],
                          ['Done', Time.utc(2026, 12, 2, 12)]])
      completed('OAR-2', [['In Progress', Time.utc(2026, 12, 2, 9)], ['In Review', Time.utc(2026, 12, 2, 10)],
                          ['Done', Time.utc(2026, 12, 2, 14)]])
      completed('OAR-3', [['In Progress', Time.utc(2026, 12, 2, 9)], ['Done', Time.utc(2026, 12, 2, 10)]])

      result = time_in_status.call

      in_review = result.statuses.find { it.name == 'In Review' }

      assert_equal [3.0, 2], [in_review.median_hours, in_review.count]
    end

    test 'statuses come in the order issues reach them' do
      completed('OAR-1', [['To Do', Time.utc(2026, 12, 2, 9)], ['In Progress', Time.utc(2026, 12, 2, 10)],
                          ['Code Review', Time.utc(2026, 12, 2, 11)], ['Done', Time.utc(2026, 12, 2, 12)]])

      result = time_in_status.call

      assert_equal ['To Do', 'In Progress', 'Code Review'], result.statuses.map(&:name)
    end

    private

    def time_in_status(**)
      TimeInStatus.new(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 13), **)
    end

    def completed(key, statuses)
      issue = Issue.create!(external_id: key, status: 'Done', completed_at: statuses.last.last)
      statuses.each_with_index do |(to_status, changed_at), index|
        issue.status_changes.create!(external_id: index.to_s, to_status:, changed_at:)
      end
    end
  end
end
