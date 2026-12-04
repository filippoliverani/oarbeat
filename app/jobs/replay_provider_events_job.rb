# frozen_string_literal: true

class ReplayProviderEventsJob < ApplicationJob
  def perform(provider, scope = 'unprocessed')
    events = ProviderEvent.where(provider:)
    events = events.unprocessed unless scope == 'all'

    events.find_each { |event| ProcessProviderEventJob.perform_later(event, force: scope == 'all') }
  end
end
