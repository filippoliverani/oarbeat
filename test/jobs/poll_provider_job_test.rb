# frozen_string_literal: true

require 'test_helper'

class PollProviderJobTest < ActiveJob::TestCase
  setup do
    @connection = ProviderConnection.create!(provider: 'github', enabled: true)
    @poller = FakePoller.new(@connection)
    Rails.application.config.x.poller_for = ->(_connection) { @poller }
  end

  test 'a poll that fails with a provider error records it on the connection and a later clean poll clears it' do # rubocop:disable Minitest/MultipleAssertions -- the failed poll, then the clean one
    @poller.fail_on(1, Providers::ApiError.new('GitHub answered 502', status: 502, body: ''))
    assert_raises(Providers::ApiError) { PollProviderJob.perform_now('github') }
    assert_equal 'GitHub answered 502', @connection.reload.last_sync_error

    PollProviderJob.perform_now('github')

    assert_nil @connection.reload.last_sync_error
    assert_nil @connection.last_sync_error_at
    assert_equal 2, @poller.asked_since.size
  end

  test 'a scheduled poll during a running backfill makes no request and records nothing' do
    @connection.update!(backfill_started_at: 1.hour.ago)

    PollProviderJob.perform_now('github')

    assert_empty @poller.asked_since
    assert_nil @connection.reload.last_synced_at
    assert_nil @connection.last_sync_error
  end

  test 'a scheduled poll of a disabled connection makes no request' do
    @connection.update!(enabled: false)

    PollProviderJob.perform_now('github')

    assert_empty @poller.asked_since
  end

  test 'a scheduled poll of a provider that was never connected makes no request' do
    PollProviderJob.perform_now('heroku')

    assert_empty @poller.asked_since
  end
end
