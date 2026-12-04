# frozen_string_literal: true

class ProcessProviderEventJob < ApplicationJob
  def perform(event, force: false)
    return if event.processed_at && !force
    return unless (normalizer = Providers.normalizer_for(event.provider))

    normalizer.new.call(event)
    event.processed!
  rescue StandardError => e
    event.failed!(e)
    raise
  end
end
