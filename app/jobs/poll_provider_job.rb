# frozen_string_literal: true

class PollProviderJob < ApplicationJob
  limits_concurrency to: 1, key: ->(provider) { provider }, group: 'provider_sync', duration: 30.minutes,
                     on_conflict: :discard

  def perform(provider)
    connection = ProviderConnection.find_by(provider:)
    return unless connection&.enabled?
    return if connection.backfilling?

    poll(connection)
  end

  private

  def poll(connection)
    started_at = Time.current
    poller = Providers.poller_for(connection)
    poller.each_page(since: (connection.last_synced_at || 1.day.ago) - 5.minutes) do |envelopes, _next_cursor|
      poller.ingest_page(envelopes)
    end
    connection.update!(last_synced_at: started_at, last_sync_error: nil, last_sync_error_at: nil)
  rescue Providers::ApiError, Providers::Http::Error => e
    connection.update!(last_sync_error: e.message.truncate(200), last_sync_error_at: Time.current)
    raise unless e.is_a?(Providers::RateLimited)
  end
end
