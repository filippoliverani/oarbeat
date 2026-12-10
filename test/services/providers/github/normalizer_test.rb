# frozen_string_literal: true

require 'test_helper'

module Providers
  module Github
    class NormalizerTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength -- one test per planned Verify entry
      setup do
        ProviderConnection.create!(provider: 'github', settings: { 'repo' => 'acme/shop' })
      end

      test 'a merged pull_request event creates the pull request with size, branch, jira key and merge sha' do
        expected = {
          'number' => 42, 'author' => 'carol', 'state' => 'merged', 'head_branch' => 'SHOP-123-express-checkout',
          'jira_issue_key' => 'SHOP-123', 'merge_commit_sha' => 'e5bd3914e2e596debea16f433f57875b5b90bcd6',
          'additions' => 120, 'deletions' => 30, 'changed_files' => 7,
          'merged_at' => Time.utc(2026, 12, 3, 16), 'opened_at' => Time.utc(2026, 12, 1, 9)
        }

        normalize 'pull_request', fixture('pull_request_merged')

        assert_equal expected, PullRequest.sole.attributes.slice(*expected.keys)
      end

      test 'normalizing the same pull_request event twice leaves one pull request' do
        2.times { normalize 'pull_request', fixture('pull_request_merged') }

        assert_equal 1, PullRequest.count
      end

      test 'an open pull request does not store merge_commit_sha' do
        normalize 'pull_request', fixture('pull_request_opened')

        assert_nil PullRequest.sole.merge_commit_sha
      end

      test 'a review event arriving before its pull request creates a stub pull request and the review' do
        normalize 'pull_request_review', review_on_stub

        pull_request = PullRequest.sole

        assert_equal [43, nil], [pull_request.number, pull_request.title]
        assert_equal ['bob'], pull_request.pr_reviews.pluck(:reviewer)
      end

      test 'a review event after a full pull_request event keeps the stored size' do
        normalize 'pull_request', fixture('pull_request_opened')

        normalize 'pull_request_review', fixture('pull_request_review_submitted')

        assert_equal [48, 6, 3], PullRequest.sole.values_at(:additions, :deletions, :changed_files)
      end

      test 'reviews on two different head commits count two review rounds ' \
           'and two reviewers on the same commit count one' do
        normalize 'pull_request_review', review(id: 1, reviewer: 'alice', commit_sha: 'aaa')
        normalize 'pull_request_review', review(id: 2, reviewer: 'bob', commit_sha: 'aaa')

        normalize 'pull_request_review', review(id: 3, reviewer: 'alice', commit_sha: 'bbb')

        assert_equal 2, PullRequest.sole.review_cycles
      end

      test 'the first review by someone other than the author sets first_reviewed_at' do
        normalize 'pull_request_review',
                  review(id: 1, reviewer: 'carol', state: 'commented', submitted_at: '2026-12-04T11:00:00Z')

        normalize 'pull_request_review', review(id: 2, reviewer: 'bob', submitted_at: '2026-12-04T15:30:00Z')

        assert_equal Time.utc(2026, 12, 4, 15, 30), PullRequest.sole.first_reviewed_at
      end

      test 'a review by a bot or an excluded login sets no first review and no round' do
        ProviderConnection.for('github').update!(settings: { 'repo' => 'acme/shop', 'excluded_logins' => 'dave' })
        normalize 'pull_request_review', review(id: 1, reviewer: 'review-bot[bot]')

        normalize 'pull_request_review', review(id: 2, reviewer: 'Dave')

        assert_equal [nil, 0], PullRequest.sole.values_at(:first_reviewed_at, :review_cycles)
      end

      test 'a review that arrived before its pull request counts once the pull request event names the author' do
        normalize 'pull_request_review', review_on_stub

        normalize 'pull_request', fixture('pull_request_opened')

        assert_equal [Time.utc(2026, 12, 4, 15, 30), 1], PullRequest.sole.values_at(:first_reviewed_at, :review_cycles)
      end

      test 'normalizing the same review event twice leaves one review' do
        2.times { normalize 'pull_request_review', fixture('pull_request_review_submitted') }

        assert_equal 1, PrReview.count
      end

      test 'a pull_request_commits event arriving before its pull request creates a stub and attaches the commits, ' \
           'and the later pull_request event fills the stub' do
        normalize 'pull_request_commits', fixture('pull_request_commits')

        normalize 'pull_request', fixture('pull_request_merged')

        pull_request = PullRequest.sole

        assert_equal 'Add express checkout', pull_request.title
        assert_equal %w[6dcb09b5b57875f334f61aebed695e2e4193db5e 7638417db6d59f3c431d3e1f261cc637155684cd],
                     pull_request.commits.order(:sha).pluck(:sha)
      end

      test 'commits from a pull_request_commits event set first_commit_at to the earliest authored date, ' \
           'once on replay' do
        normalize 'pull_request_commits', fixture('pull_request_commits')

        normalize 'pull_request_commits', fixture('pull_request_commits')

        assert_equal Time.utc(2026, 11, 30, 14, 20), PullRequest.sole.first_commit_at
        assert_equal 2, Commit.count
      end

      test 'deployment_commits links commits to the earliest deploy whichever event is processed first' do
        earlier = Deployment.create!(external_id: 'rel-earlier', deployed_at: Time.utc(2026, 12, 3, 17))
        later = Deployment.create!(external_id: 'rel-later', deployed_at: Time.utc(2026, 12, 5, 10))

        normalize 'deployment_commits', deployment_commits(later)

        assert_equal [later.id], Commit.distinct.pluck(:deployment_id)

        normalize 'deployment_commits', deployment_commits(earlier)

        assert_equal [earlier.id], Commit.distinct.pluck(:deployment_id)

        normalize 'deployment_commits', deployment_commits(later)

        assert_equal [earlier.id], Commit.distinct.pluck(:deployment_id)
      end

      test 'a pull_request event stores its label names, and reprocessing it fills the labels of a pull request ' \
           'stored without them' do
        event = ProviderEvent.create!(provider: 'github', event_type: 'pull_request', external_id: 'delivery-1',
                                      payload: fixture('pull_request_merged'), occurred_at: Time.current)
        ProcessProviderEventJob.perform_now(event)
        stored = PullRequest.sole.labels
        PullRequest.sole.update_columns(labels: []) # rubocop:disable Rails/SkipsModelValidations -- stands in for a PR stored before labels existed

        ProcessProviderEventJob.perform_now(event, force: true)

        assert_equal [%w[enhancement ai-assisted], %w[enhancement ai-assisted]], [stored, PullRequest.sole.labels]
      end

      test 'pull_request_files events store per-file stats once on replay' do
        normalize 'pull_request', fixture('pull_request_merged')

        2.times { normalize 'pull_request_files', files_payload }

        assert_equal [['app/models/order.rb', 40, 10], ['test/models/order_test.rb', 25, 0]],
                     PullRequestFile.order(:path).pluck(:path, :additions, :deletions)
      end

      test 'a pull_request_files event arriving before its pull request creates a stub and stores the files' do
        normalize 'pull_request_files', files_payload

        assert_equal [42, 2], [PullRequest.sole.number, PullRequest.sole.pull_request_files.count]
      end

      private

      def deployment_commits(deployment)
        fixture('deployment_commits').merge('deployment_external_id' => deployment.external_id)
      end

      def review(id:, reviewer:, commit_sha: 'aaa', state: 'approved', submitted_at: '2026-12-04T15:30:00Z')
        fixture('pull_request_review_submitted').tap do |payload|
          payload['review'].merge!('id' => id, 'user' => { 'login' => reviewer }, 'commit_id' => commit_sha,
                                   'state' => state, 'submitted_at' => submitted_at)
        end
      end

      def review_on_stub
        fixture('pull_request_review_submitted').tap do |payload|
          payload['pull_request'] = payload['pull_request'].slice('id', 'number')
        end
      end

      def files_payload
        {
          'pull_request' => fixture('pull_request_merged')['pull_request'].slice('id', 'number'),
          'files' => [{ 'filename' => 'app/models/order.rb', 'additions' => 40, 'deletions' => 10 },
                      { 'filename' => 'test/models/order_test.rb', 'additions' => 25, 'deletions' => 0 }]
        }
      end

      def normalize(event_type, payload)
        Normalizer.new.call(ProviderEvent.new(provider: 'github', event_type:, payload:))
      end

      def fixture(name)
        JSON.parse(file_fixture("providers/github/#{name}.json").read)
      end
    end
  end
end
