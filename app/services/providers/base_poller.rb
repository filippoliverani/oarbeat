# frozen_string_literal: true

module Providers
  class BasePoller
    def self.backfillable? = true

    def initialize(connection, client: Providers.client_for(connection))
      @connection = connection
      @client = client
    end

    def each_page(since:, cursor: nil)
      raise NotImplementedError
    end

    def ingest_page(envelopes)
      envelopes.each { |envelope| ProviderEvent.ingest(provider: connection.provider, **envelope) }
    end

    protected

    attr_reader :client, :connection

    def seen?(external_id)
      ProviderEvent.exists?(provider: connection.provider, external_id:)
    end
  end
end
