# frozen_string_literal: true

require 'test_helper'

class ProcessProviderEventJobTest < ActiveJob::TestCase
  setup do
    ProviderConnection.create!(provider: 'github', enabled: true, settings: { 'repo' => 'acme/shop' })
  end

  test 'a processed event gets processed_at' do
    event = ingest('pull_request', github_fixture('pull_request_merged'))

    ProcessProviderEventJob.perform_now(event)

    assert_not_nil event.reload.processed_at
  end

  test 'a payload the normalizer cannot read records error_message and re-raises' do
    event = ingest('pull_request', { 'action' => 'opened' })

    assert_raises(NoMethodError) { ProcessProviderEventJob.perform_now(event) }

    assert_match(/\ANoMethodError: /, event.reload.error_message)
    assert_nil event.processed_at
  end

  test 'a failed event is processed on replay once its cause is gone' do # rubocop:disable Minitest/MultipleAssertions -- the failure, then the replayed success
    event = ingest('deployment_commits', github_fixture('deployment_commits'))
    assert_raises(ActiveRecord::RecordNotFound) { perform_enqueued_jobs }
    assert_not_nil event.reload.error_message
    deployment = Deployment.create!(external_id: '01234567-89ab-cdef-0123-456789abcdef', deployed_at: 1.day.ago)

    perform_enqueued_jobs { ReplayProviderEventsJob.perform_now('github') }

    assert_not_nil event.reload.processed_at
    assert_nil event.error_message
    assert_equal [deployment.id], Commit.distinct.pluck(:deployment_id)
  end

  test 'reprocessing all events runs a processed event through the normalizer again' do
    ingest('pull_request', github_fixture('pull_request_merged'))
    perform_enqueued_jobs
    PullRequest.delete_all

    perform_enqueued_jobs { ReplayProviderEventsJob.perform_now('github', 'all') }

    assert_equal 42, PullRequest.sole.number
  end

  private

  def ingest(event_type, payload)
    ProviderEvent.ingest(provider: 'github', event_type:, external_id: "delivery-#{event_type}", payload:)
  end

  def github_fixture(name)
    JSON.parse(file_fixture("providers/github/#{name}.json").read)
  end
end
