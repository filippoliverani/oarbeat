# frozen_string_literal: true

module Providers
  module Heroku
    class Poller < BasePoller
      def each_page(since:, cursor: nil)
        loop do
          releases, next_range = client.releases(range: cursor)
          cursor = (next_range unless releases.any? { created_at(it) < since })
          yield release_envelopes(releases, since), cursor
          break unless cursor
        end
      end

      private

      def release_envelopes(releases, since)
        releases.select { updated_at(it) >= since && Normalizer::CODE_RELEASE.match?(it['description']) }
                .filter_map { release_envelope(it) }
      end

      def release_envelope(release)
        external_id = "poll:release:#{release['id']}:#{release['updated_at']}"
        return if seen?(external_id)

        {
          event_type: 'release:polled', external_id:, occurred_at: release['created_at'],
          payload: { 'data' => release, 'slug_commit' => slug_commit(release) }
        }
      end

      def slug_commit(release)
        return unless (slug_id = release.dig('slug', 'id'))

        client.slug_commit(slug_id)
      end

      def created_at(release)
        Time.iso8601(release['created_at'])
      end

      def updated_at(release)
        Time.iso8601(release['updated_at'])
      end
    end
  end
end
