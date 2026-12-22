# frozen_string_literal: true

require 'test_helper'

class SessionTest < ActiveSupport::TestCase
  test 'clearing expired sessions keeps the ones still signed in' do
    expired = users(:alice).sessions.create!(created_at: 8.days.ago)
    current = users(:alice).sessions.create!(created_at: 6.days.ago)

    Session.expired.delete_all

    assert_equal [current], Session.where(id: [expired, current])
  end
end
