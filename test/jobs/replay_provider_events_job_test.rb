# frozen_string_literal: true

require 'test_helper'

class ReplayProviderEventsJobTest < ActiveJob::TestCase
  test 'replaying unprocessed events enqueues one processing job per unprocessed event and none for processed ones' do
    unprocessed = create_event(external_id: 'delivery-1')
    failed = create_event(external_id: 'delivery-2', error_message: 'KeyError: key not found: "action"')
    create_event(external_id: 'delivery-3', processed_at: 1.hour.ago)

    ReplayProviderEventsJob.perform_now('github')

    assert_enqueued_jobs 2, only: ProcessProviderEventJob
    assert_enqueued_with job: ProcessProviderEventJob, args: [unprocessed, { force: false }]
    assert_enqueued_with job: ProcessProviderEventJob, args: [failed, { force: false }]
  end

  test 'replaying all events enqueues processed events with force' do
    event = create_event(external_id: 'delivery-1', processed_at: 1.hour.ago)

    ReplayProviderEventsJob.perform_now('github', 'all')

    assert_enqueued_with job: ProcessProviderEventJob, args: [event, { force: true }]
  end

  private

  def create_event(**attributes)
    ProviderEvent.create!(
      provider: 'github', event_type: 'pull_request', payload: {}, occurred_at: 2.hours.ago, **attributes
    )
  end
end
