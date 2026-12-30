# frozen_string_literal: true

module Providers
  module Github
    class PullRequestEnvelopes
      def initialize(pull, client:, seen:)
        @pull = pull
        @client = client
        @seen = seen
      end

      def call
        [*detail_envelopes, *commits_envelopes, *reviews_envelopes, *files_envelopes]
      end

      private

      attr_reader :client, :pull, :seen

      def detail_envelopes
        unless_seen("poll:pull_request:#{id}:#{updated_at}") do |external_id|
          payload = { 'action' => 'polled', 'pull_request' => client.pull_request(number) }
          [envelope('pull_request', external_id, payload)]
        end
      end

      def commits_envelopes
        unless_seen("poll:pull_request_commits:#{id}:#{head_sha}") do |external_id|
          payload = { 'pull_request' => pull.slice('id', 'number'), 'commits' => client.pull_request_commits(number) }
          [envelope('pull_request_commits', external_id, payload)]
        end
      end

      def reviews_envelopes
        unless_seen("poll:pull_request_reviews:#{id}:#{updated_at}") do |external_id|
          polled = { 'pull_request' => pull.slice('id', 'number') }
          [*client.pull_request_reviews(number).map { review_envelope(it) },
           envelope('pull_request_reviews_polled', external_id, polled)]
        end
      end

      def files_envelopes
        return [] if closed_without_merge?

        unless_seen("poll:pull_request_files:#{id}:#{head_sha}") do |external_id|
          files = client.pull_request_files(number).map { it.slice('filename', 'additions', 'deletions') }
          payload = { 'pull_request' => pull.slice('id', 'number', 'updated_at').merge('head_sha' => head_sha),
                      'files' => files }
          [envelope('pull_request_files', external_id, payload)]
        end
      end

      def review_envelope(review)
        submitted_at = review['submitted_at']
        payload = { 'review' => review,
                    'pull_request' => pull.slice('id', 'number', 'user', 'head', 'title', 'created_at') }
        envelope('pull_request_review', "poll:pull_request_review:#{review['id']}:#{submitted_at}", payload,
                 occurred_at: submitted_at || updated_at)
      end

      def unless_seen(external_id)
        seen.call(external_id) ? [] : yield(external_id)
      end

      def envelope(event_type, external_id, payload, occurred_at: updated_at)
        { event_type:, external_id:, payload:, occurred_at: }
      end

      def id = pull['id']

      def number = pull['number']

      def updated_at = pull['updated_at']

      def head_sha = pull.dig('head', 'sha')

      def closed_without_merge?
        pull['state'] == 'closed' && pull['merged_at'].nil?
      end
    end
  end
end
