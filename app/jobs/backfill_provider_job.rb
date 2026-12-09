# frozen_string_literal: true

class BackfillProviderJob < ApplicationJob
  include ActiveJob::Continuable

  limits_concurrency to: 1, key: ->(provider, *) { provider }, group: 'provider_sync', duration: 30.minutes

  rescue_from(StandardError) do |error|
    ProviderConnection.for(arguments.first).update!(
      backfill_started_at: nil, last_sync_error: error.message.truncate(200), last_sync_error_at: Time.current
    )
    raise error
  end
  rescue_from(Providers::RateLimited) { |error| retry_job(wait: error.retry_in) }

  def perform(provider, since_iso8601)
    connection = ProviderConnection.for(provider)
    poller = Providers.poller_for(connection)
    connection.update!(backfill_started_at: Time.current) unless connection.backfilling?

    step :backfill do |step|
      poller.each_page(since: Time.iso8601(since_iso8601), cursor: step.cursor) do |envelopes, next_cursor|
        poller.ingest_page(envelopes)
        step.set!(next_cursor) if next_cursor
      end
    end

    step(:finish) { connection.update!(backfill_started_at: nil, last_sync_error: nil, last_sync_error_at: nil) }
  end
end
