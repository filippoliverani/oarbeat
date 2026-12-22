# frozen_string_literal: true

module Providers
  module Github
    class PullRequestEnvelopes
      def initialize(client:, seen:)
        @client = client
        @seen = seen
      end

      def call(pulls, since)
        pulls.select { updated_at(it) >= since }
             .flat_map { [*detail_envelopes(it), *commits_envelopes(it), *reviews_envelopes(it), *files_envelopes(it)] }
      end

      private

      attr_reader :client, :seen

      def detail_envelopes(pull)
        external_id = "poll:pull_request:#{pull['id']}:#{pull['updated_at']}"
        return [] if seen.call(external_id)

        payload = { 'action' => 'polled', 'pull_request' => client.pull_request(pull['number']) }
        [envelope('pull_request', external_id, payload, pull['updated_at'])]
      end

      def commits_envelopes(pull)
        external_id = "poll:pull_request_commits:#{pull['id']}:#{pull.dig('head', 'sha')}"
        return [] if seen.call(external_id)

        payload = { 'pull_request' => pull.slice('id', 'number'),
                    'commits' => client.pull_request_commits(pull['number']) }
        [envelope('pull_request_commits', external_id, payload, pull['updated_at'])]
      end

      def reviews_envelopes(pull)
        external_id = "poll:pull_request_reviews:#{pull['id']}:#{pull['updated_at']}"
        return [] if seen.call(external_id)

        reviews = client.pull_request_reviews(pull['number']).map { review_envelope(it, pull) }
        polled = { 'pull_request' => pull.slice('id', 'number') }
        [*reviews, envelope('pull_request_reviews_polled', external_id, polled, pull['updated_at'])]
      end

      def files_envelopes(pull)
        return [] if pull['state'] == 'closed' && pull['merged_at'].nil?

        head_sha = pull.dig('head', 'sha')
        external_id = "poll:pull_request_files:#{pull['id']}:#{head_sha}"
        return [] if seen.call(external_id)

        files = client.pull_request_files(pull['number']).map { it.slice('filename', 'additions', 'deletions') }
        payload = { 'pull_request' => pull.slice('id', 'number', 'updated_at').merge('head_sha' => head_sha),
                    'files' => files }
        [envelope('pull_request_files', external_id, payload, pull['updated_at'])]
      end

      def review_envelope(review, pull)
        payload = { 'review' => review,
                    'pull_request' => pull.slice('id', 'number', 'user', 'head', 'title', 'created_at') }
        envelope('pull_request_review', "poll:pull_request_review:#{review['id']}:#{review['submitted_at']}", payload,
                 review['submitted_at'] || pull['updated_at'])
      end

      def envelope(event_type, external_id, payload, occurred_at)
        { event_type:, external_id:, payload:, occurred_at: }
      end

      def updated_at(pull)
        Time.iso8601(pull['updated_at'])
      end
    end
  end
end
