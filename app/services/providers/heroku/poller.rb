# frozen_string_literal: true

module Providers
  module Heroku
    class Poller < BasePoller
      FIRST_RELEASES = 'version ..; order=desc,max=100'

      def each_page(since:, cursor: nil)
        cursor = { 'app' => apps.first, 'range' => cursor } unless cursor.is_a?(Hash)
        while cursor
          releases, next_range = client.releases(app: cursor['app'], range: cursor['range'] || FIRST_RELEASES)
          next_range = nil if releases.any? { created_at(it) < since }
          cursor = next_cursor(cursor['app'], next_range)
          yield release_envelopes(releases, since), cursor
        end
      end

      def release_envelope(release)
        ReleaseEnvelope.new(release, client:, seen: method(:seen?)).call
      end

      private

      def apps
        @apps ||= Apps.new(connection).names
      end

      def next_cursor(app, next_range)
        return { 'app' => app, 'range' => next_range } if next_range

        following = apps.drop_while { it != app }.second
        { 'app' => following, 'range' => nil } if following
      end

      def release_envelopes(releases, since)
        releases.select { updated_at(it) >= since && Normalizer::CODE_RELEASE.match?(it['description']) }
                .filter_map { release_envelope(it) }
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
