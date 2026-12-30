# frozen_string_literal: true

module Providers
  module Heroku
    class ReleaseEnvelope
      def initialize(release, client:, seen:)
        @release = release
        @client = client
        @seen = seen
      end

      def call
        return if seen.call(external_id)

        {
          event_type: 'release:polled', external_id:, occurred_at: release['created_at'],
          payload: { 'data' => release, 'slug_commit' => slug_commit }
        }
      end

      private

      attr_reader :client, :release, :seen

      def external_id
        "poll:release:#{release['id']}:#{release['updated_at']}"
      end

      def slug_commit
        return unless (slug_id = release.dig('slug', 'id'))

        client.slug_commit(app: release.dig('app', 'name'), slug_id:)
      end
    end
  end
end
