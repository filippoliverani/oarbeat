# frozen_string_literal: true

class LinkDeploymentJob < ApplicationJob
  rescue_from(Providers::RateLimited) { |error| retry_job(wait: error.retry_in) }

  def perform(deployment)
    github = ProviderConnection.for('github')
    return unless github.enabled?
    return if ProviderConnection.for(deployment.source).backfilling?

    poller = Providers::Github::Poller.new(github)
    poller.ingest_page(poller.compare_envelopes(Deployment.with_previous_commit.where(id: deployment.id)))
  end
end
