# frozen_string_literal: true

module Providers
  module Github
    class Poller < BasePoller # rubocop:disable Metrics/ClassLength -- one poller for the pulls, compare and CI checks phases
      FIRST_PAGE = { 'phase' => 'pulls', 'page' => 1 }.freeze
      COMPARE_PHASE = { 'phase' => 'compare' }.freeze
      CHECK_RUN_FIELDS = %w[id name status conclusion started_at completed_at].freeze
      STATUS_FIELDS = %w[id context state updated_at].freeze

      def each_page(since:, cursor: nil)
        cursor ||= FIRST_PAGE
        while cursor['phase'] == 'pulls'
          pulls = client.pull_requests(page: cursor['page'])
          cursor = next_cursor(pulls, since, cursor['page'])
          yield pull_request_envelopes(pulls, since), cursor
        end
        yield compare_envelopes, nil
        yield check_envelopes, nil
      end

      private

      def next_cursor(pulls, since, page)
        return COMPARE_PHASE if pulls.empty? || updated_at(pulls.last) < since

        { 'phase' => 'pulls', 'page' => page + 1 }
      end

      def pull_request_envelopes(pulls, since)
        pulls.select { updated_at(it) >= since }
             .flat_map { [*detail_envelopes(it), *commits_envelopes(it), *reviews_envelopes(it), *files_envelopes(it)] }
      end

      def detail_envelopes(pull)
        external_id = "poll:pull_request:#{pull['id']}:#{pull['updated_at']}"
        return [] if seen?(external_id)

        payload = { 'action' => 'polled', 'pull_request' => client.pull_request(pull['number']) }
        [envelope('pull_request', external_id, payload, pull['updated_at'])]
      end

      def commits_envelopes(pull)
        external_id = "poll:pull_request_commits:#{pull['id']}:#{pull.dig('head', 'sha')}"
        return [] if seen?(external_id)

        payload = { 'pull_request' => pull.slice('id', 'number'),
                    'commits' => client.pull_request_commits(pull['number']) }
        [envelope('pull_request_commits', external_id, payload, pull['updated_at'])]
      end

      def reviews_envelopes(pull)
        external_id = "poll:pull_request_reviews:#{pull['id']}:#{pull['updated_at']}"
        return [] if seen?(external_id)

        reviews = client.pull_request_reviews(pull['number']).map { review_envelope(it, pull) }
        polled = { 'pull_request' => pull.slice('id', 'number') }
        [*reviews, envelope('pull_request_reviews_polled', external_id, polled, pull['updated_at'])]
      end

      def files_envelopes(pull)
        return [] if pull['state'] == 'closed' && pull['merged_at'].nil?

        head_sha = pull.dig('head', 'sha')
        external_id = "poll:pull_request_files:#{pull['id']}:#{head_sha}"
        return [] if seen?(external_id)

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

      def compare_envelopes
        deployments = Deployment.production_succeeded.where.not(commit_sha: nil).order(:deployed_at)
        [nil, *deployments].each_cons(2).filter_map { |previous, current| compare_envelope(previous, current) }
      end

      def compare_envelope(previous, current)
        return if current.is_rollback? || previous&.commit_sha == current.commit_sha

        external_id = "compare:#{current.external_id}:#{previous&.commit_sha || 'root'}"
        return if seen?(external_id)

        payload = { 'deployment_external_id' => current.external_id, 'commits' => shipped_commits(previous, current) }
        envelope('deployment_commits', external_id, payload, current.deployed_at)
      end

      def shipped_commits(previous, current)
        return [{ 'sha' => current.commit_sha }] unless previous

        client.compare(previous.commit_sha, current.commit_sha)
      rescue ApiError => e
        raise unless [404, 422].include?(e.status)

        [{ 'sha' => current.commit_sha }]
      end

      def check_envelopes
        PullRequest.where(state: 'open').where.not(head_sha: nil).distinct.pluck(:head_sha)
                   .filter_map { check_envelope(it) }
      end

      def check_envelope(sha)
        payload = checks_payload(sha)
        return if payload['check_runs'].empty? && payload['statuses'].empty?

        external_id = "poll:commit_checks:#{sha}:#{Digest::SHA256.hexdigest(payload.to_json).first(16)}"
        envelope('commit_checks', external_id, payload, Time.current) unless seen?(external_id)
      end

      def checks_payload(sha)
        { 'sha' => sha,
          'check_runs' => results_or_none { client.check_runs(sha) }.map { it.slice(*CHECK_RUN_FIELDS) },
          'statuses' => results_or_none { client.commit_statuses(sha) }.map { it.slice(*STATUS_FIELDS) } }
      end

      def results_or_none
        yield
      rescue ApiError => e
        raise if e.is_a?(RateLimited) || [403, 404, 422].exclude?(e.status)

        []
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
