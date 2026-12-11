# frozen_string_literal: true

class WorkInProgress
  class PullRequestRows
    DECISIVE_REVIEW_STATES = %w[approved changes_requested].freeze
    LATEST_REVIEW = 'DISTINCT ON (pr_reviews.pull_request_id) pr_reviews.pull_request_id'

    def initialize(pull_requests)
      @pull_requests = pull_requests
    end

    def call
      pull_requests.to_h { [it.id, pull_request_row(it)] }
    end

    private

    attr_reader :pull_requests

    def pull_request_ids
      @pull_request_ids ||= pull_requests.map(&:id)
    end

    def pull_request_row(pull_request)
      WorkInProgress::PullRequestRow.new(pull_request:, state: state(pull_request), ci: ci_state(pull_request),
                                         last_activity_at: last_activity_at(pull_request))
    end

    def state(pull_request)
      return 'deployed' if shipped_ids.include?(pull_request.id)
      return 'merged' if pull_request.merged_at
      return 'draft' if pull_request.draft
      return 'waiting_for_review' if pull_request.first_reviewed_at.nil?

      decisive_review_states.fetch(pull_request.id, 'in_review')
    end

    def ci_state(pull_request)
      ci_states[pull_request.head_sha] if pull_request.merged_at.nil?
    end

    def last_activity_at(pull_request)
      [pull_request.opened_at, pull_request.head_pushed_at, latest_commits[pull_request.id],
       latest_reviews[pull_request.id], pull_request.merged_at].compact.max
    end

    def latest_commits
      @latest_commits ||= Commit.where(pull_request_id: pull_request_ids).group(:pull_request_id).maximum(:authored_at)
    end

    def latest_reviews
      @latest_reviews ||= PrReview.where(pull_request_id: pull_request_ids).group(:pull_request_id)
                                  .maximum(:submitted_at)
    end

    def decisive_review_states
      @decisive_review_states ||= PrReview.given.where(pull_request_id: pull_request_ids, state: DECISIVE_REVIEW_STATES)
                                          .order('pr_reviews.pull_request_id', 'pr_reviews.submitted_at DESC',
                                                 'pr_reviews.id DESC')
                                          .pluck(Arel.sql(LATEST_REVIEW), 'pr_reviews.state').to_h
    end

    def shipped_ids
      @shipped_ids ||= PullRequest.where(id: pull_request_ids).where(PullRequest::SHIPPED).pluck(:id)
    end

    def ci_states
      @ci_states ||= CommitCheck.ci_states(pull_requests.select { it.merged_at.nil? }.filter_map(&:head_sha))
    end
  end
end
