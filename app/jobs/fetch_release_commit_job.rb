# frozen_string_literal: true

class FetchReleaseCommitJob < ApplicationJob
  rescue_from(Providers::RateLimited) { |error| retry_job(wait: error.retry_in) }

  def perform(deployment)
    connection = ProviderConnection.for('heroku')
    return if !connection.enabled? || connection.backfilling?

    client = Providers.client_for(connection)
    poller = Providers::Heroku::Poller.new(connection, client:)
    release = client.release(app: deployment.service, id: deployment.external_id)
    poller.ingest_page([poller.release_envelope(release)].compact)
  end
end
