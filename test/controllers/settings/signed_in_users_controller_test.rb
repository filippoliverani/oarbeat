# frozen_string_literal: true

require 'test_helper'

module Settings
  class SignedInUsersControllerTest < ActionDispatch::IntegrationTest
    test 'signing a user out ends every session of theirs and no one else\'s' do
      bob = open_session
      bob.extend(SessionTestHelper)
      bob.sign_in_as users(:bob)
      users(:bob).sessions.create!
      sign_in_as_admin

      delete settings_signed_in_user_path(users(:bob))
      bob.get delivery_path

      assert_redirected_to settings_signed_in_users_path
      bob.assert_redirected_to root_path

      assert_equal [0, 1], [users(:bob).sessions.count, users(:alice).sessions.count]
    end

    test 'the list names users with a live session only' do
      users(:bob).sessions.create!(created_at: 8.days.ago)
      sign_in_as_admin

      get settings_signed_in_users_path

      assert_equal ['Sign out alice'], css_select('button[aria-label^="Sign out "]').pluck('aria-label')
    end

    test 'the Settings links name all five pages and mark the open one' do
      sign_in_as_steward(admin: true)

      get settings_signed_in_users_path

      assert_equal ['Connections', 'Signed-in users', 'Event markers', 'Attribution rules', 'Jira accounts'],
                   css_select('nav[aria-label="Settings"] a').map(&:text)
      assert_select 'nav[aria-label="Settings"] a[aria-current=page]', text: 'Signed-in users', count: 1
    end

    test 'a member can neither open the list nor sign anyone out' do
      users(:alice).sessions.create!
      sign_in_as users(:bob)

      get settings_signed_in_users_path
      index_status = response.status
      delete settings_signed_in_user_path(users(:alice))

      assert_equal [404, 404, 1], [index_status, response.status, users(:alice).sessions.count]
    end
  end
end
