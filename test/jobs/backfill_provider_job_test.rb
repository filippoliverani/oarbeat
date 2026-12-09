# frozen_string_literal: true

require 'test_helper'
require 'active_job/continuation/test_helper'

class BackfillProviderJobTest < ActiveJob::TestCase
  include ActiveJob::Continuation::TestHelper

  setup do
    @connection = ProviderConnection.create!(provider: 'github', enabled: true)
    @poller = FakePoller.new(@connection)
    Rails.application.config.x.poller_for = ->(_connection) { @poller }
  end

  test 'a backfill interrupted at page two resumes from page two and ingests every page once' do # rubocop:disable Minitest/MultipleAssertions -- before and after the resume
    BackfillProviderJob.perform_later('github', '2026-11-04T00:00:00Z')

    interrupt_job_during_step(BackfillProviderJob, :backfill, cursor: 2) { perform_enqueued_jobs }

    assert_equal %w[page-1], @poller.ingested
    assert_predicate @connection.reload, :backfilling?

    perform_enqueued_jobs

    assert_equal %w[page-1 page-2 page-3], @poller.ingested
    assert_not_predicate @connection.reload, :backfilling?
  end

  test "a backfill rate limited after it advanced resumes after 5 seconds, then waits for the provider's reset time" do # rubocop:disable Minitest/MultipleAssertions -- one round per execution
    freeze_time
    @poller.fail_on(2, rate_limited(reset_at: 10.minutes.from_now), times: 2)
    BackfillProviderJob.perform_later('github', '2026-11-04T00:00:00Z')

    perform_enqueued_jobs

    assert_equal %w[page-1], @poller.ingested
    assert_enqueued_with job: BackfillProviderJob, at: 5.seconds.from_now

    perform_enqueued_jobs

    assert_equal %w[page-1], @poller.ingested
    assert_enqueued_with job: BackfillProviderJob, at: 10.minutes.from_now

    perform_enqueued_jobs

    assert_equal %w[page-1 page-2 page-3], @poller.ingested
    assert_no_enqueued_jobs only: BackfillProviderJob
    assert_not_predicate @connection.reload, :backfilling?
  end

  test "a backfill rate limited on its first page retries at the provider's reset time" do # rubocop:disable Minitest/MultipleAssertions -- before and after the retry
    freeze_time
    @poller.fail_on(1, rate_limited(reset_at: 10.minutes.from_now))
    BackfillProviderJob.perform_later('github', '2026-11-04T00:00:00Z')

    perform_enqueued_jobs

    assert_enqueued_jobs 1, only: BackfillProviderJob
    assert_enqueued_with job: BackfillProviderJob, at: 10.minutes.from_now
    assert_empty @poller.ingested
    assert_predicate @connection.reload, :backfilling?

    perform_enqueued_jobs

    assert_equal %w[page-1 page-2 page-3], @poller.ingested
  end

  test 'a backfill that fails with a provider error clears the running mark and records the error' do
    @poller.fail_on(1, Providers::ApiError.new('GitHub answered 500', status: 500, body: ''))

    assert_raises(Providers::ApiError) { BackfillProviderJob.perform_now('github', '2026-11-04T00:00:00Z') }

    assert_not_predicate @connection.reload, :backfilling?
    assert_equal 'GitHub answered 500', @connection.last_sync_error
  end

  test 'a backfill that fails with an error of its own clears the running mark' do
    @poller.fail_on(1, RuntimeError.new('undefined method for nil'))

    assert_raises(RuntimeError) { BackfillProviderJob.perform_now('github', '2026-11-04T00:00:00Z') }

    assert_not_predicate @connection.reload, :backfilling?
  end

  private

  def rate_limited(reset_at:)
    Providers::RateLimited.new('GitHub rate limit reached', reset_at:, status: 403, body: '')
  end
end
