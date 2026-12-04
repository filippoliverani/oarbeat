# frozen_string_literal: true

require 'test_helper'

class UserTest < ActiveSupport::TestCase
  test 'a user who signs in for the first time is a member' do
    user = User.from_omniauth(github_auth(uid: '3001', nickname: 'carol', name: 'Carol'))

    assert_equal 'member', user.reload.role
    assert_not user.steward?
  end

  test 'signing in again keeps the role' do
    alice = users(:alice)
    alice.update!(role: :steward)

    User.from_omniauth(github_auth(uid: alice.github_uid, nickname: 'alice', name: 'Alice Renamed'))

    assert_equal 'Alice Renamed', alice.reload.name
    assert_predicate alice, :steward?
  end

  test 'the database refuses a role that is neither member nor steward' do
    assert_raises(ActiveRecord::StatementInvalid) do
      User.where(id: users(:alice).id).update_all(role: 'owner') # rubocop:disable Rails/SkipsModelValidations -- the database constraint is under test, not the model
    end
  end

  private

  def github_auth(uid:, nickname:, name:)
    OmniAuth::AuthHash.new(provider: 'github', uid:, info: { nickname:, name:, image: nil })
  end
end
