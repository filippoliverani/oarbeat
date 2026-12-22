# frozen_string_literal: true

require 'test_helper'

class UserTest < ActiveSupport::TestCase
  test 'a user who signs in for the first time is a member' do
    user = User.from_omniauth(github_auth(uid: '3001', nickname: 'carol', name: 'Carol'))

    assert_not user.reload.steward?
    assert_not user.admin?
  end

  test 'signing in again keeps the role' do
    alice = users(:alice)
    alice.update!(steward: true, admin: true)

    User.from_omniauth(github_auth(uid: alice.github_uid, nickname: 'alice', name: 'Alice Renamed'))

    assert_equal 'Alice Renamed', alice.reload.name
    assert_predicate alice, :steward?
    assert_predicate alice, :admin?
  end

  test 'the first admin login becomes admin when no admin exists' do
    auth = github_auth(uid: '3001', nickname: 'Carol', name: 'Carol')

    assert_predicate User.from_omniauth(auth, first_admin_login: 'carol').reload, :admin?
  end

  test 'the first admin login does not become admin once another admin exists' do
    users(:alice).update!(admin: true)
    auth = github_auth(uid: '3001', nickname: 'carol', name: 'Carol')

    assert_not User.from_omniauth(auth, first_admin_login: 'carol').admin?
  end

  test 'another login does not become admin' do
    auth = github_auth(uid: '3001', nickname: 'carol', name: 'Carol')

    assert_not User.from_omniauth(auth, first_admin_login: 'dave').admin?
  end

  private

  def github_auth(uid:, nickname:, name:)
    OmniAuth::AuthHash.new(provider: 'github', uid:, info: { nickname:, name:, image: nil })
  end
end
