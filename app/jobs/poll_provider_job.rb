# frozen_string_literal: true

class PollProviderJob < ApplicationJob
  limits_concurrency to: 1, key: ->(provider) { provider }, group: 'provider_sync', duration: 30.minutes,
                     on_conflict: :discard

  rescue_from(Providers::ApiError, Providers::Http::Error) do |error|
    record_failure(error)
    raise error
  end
  rescue_from(Providers::RateLimited) { |error| record_failure(error) }

  def perform(provider)
    @connection = ProviderConnection.find_by(provider:)
    return unless @connection&.enabled?
    return if @connection.backfilling?

    poll
  end

  private

  def poll
    started_at = Time.current
    poller = Providers.poller_for(@connection)
    poller.each_page(since: (@connection.last_synced_at || 1.day.ago) - 5.minutes) do |envelopes, _next_cursor|
      poller.ingest_page(envelopes)
    end
    @connection.update!(last_synced_at: started_at, last_sync_error: nil, last_sync_error_at: nil)
  end

  def record_failure(error)
    @connection.update!(last_sync_error: error.message.truncate(200), last_sync_error_at: Time.current)
  end
end
