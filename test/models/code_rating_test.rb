# frozen_string_literal: true

require 'test_helper'

class CodeRatingTest < ActiveSupport::TestCase
  test "a file's rating is A up to 30 minutes of technical debt and drops a letter each time the debt doubles" do
    ratings = [0, 30, 31, 60, 61, 120, 121, 240, 241, nil].map { CodeRating.for(it) }

    assert_equal ['A', 'A', 'B', 'B', 'C', 'C', 'D', 'D', 'F', nil], ratings
  end
end
