# frozen_string_literal: true

require 'test_helper'

class ApplicationControllerTest < ActiveSupport::TestCase
  test 'a member sees only the person whose login is exactly their own' do
    Current.session = users(:alice).sessions.create!

    assert_equal(['alice'], ['alice', 'Alice', 'bob', '', nil].select { sees_person?(it) })
  end

  test 'a signed-out visitor sees no person, not even a missing login' do
    assert_empty(['alice', '', nil].select { sees_person?(it) })
  end

  private

  def sees_person?(login) = ApplicationController.new.helpers.sees_person?(login)
end
