# frozen_string_literal: true

require 'test_helper'

module Providers
  module Github
    class NormalizerTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength -- one test per planned Verify entry
      HEAD_SHA = 'aa218f56b14c9653891f9e74264a383fa43fefbd'

      setup do
        ProviderConnection.create!(provider: 'github', settings: { 'repo' => 'acme/shop' })
      end

      test 'a merged pull_request event creates the pull request with size, branch, jira key and merge sha' do
        expected = {
          'number' => 42, 'author' => 'carol', 'state' => 'merged', 'head_branch' => 'SHOP-123-express-checkout',
          'jira_issue_key' => 'SHOP-123', 'merge_commit_sha' => 'e5bd3914e2e596debea16f433f57875b5b90bcd6',
          'additions' => 120, 'deletions' => 30, 'changed_files' => 7,
          'merged_at' => Time.utc(2026, 12, 3, 16), 'opened_at' => Time.utc(2026, 12, 1, 9),
          'head_sha' => '6dcb09b5b57875f334f61aebed695e2e4193db5e', 'head_pushed_at' => Time.utc(2026, 12, 3, 16)
        }

        normalize 'pull_request', fixture('pull_request_merged')

        assert_equal expected, PullRequest.sole.attributes.slice(*expected.keys)
      end

      test 'a pull request is stored with the repository it belongs to' do
        ProviderConnection.for('github').update!(settings: { 'repo' => 'acme/shop, acme/api' })

        normalize 'pull_request', fixture('pull_request_merged').merge('repository' => { 'full_name' => 'acme/api' })

        assert_equal 'acme/api', PullRequest.sole.repository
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

      test 'a pull_request_files event for a new head commit replaces the stored file list' do
        normalize 'pull_request', pushed('a' * 40, at: '2026-12-04T10:00:00Z')
        normalize 'pull_request_files', head_files('a' * 40, %w[app/models/order.rb app/models/old.rb])
        normalize 'pull_request', pushed('b' * 40, at: '2026-12-05T10:00:00Z')

        normalize 'pull_request_files', head_files('b' * 40, %w[app/models/order.rb])

        assert_equal ['app/models/order.rb'], PullRequestFile.pluck(:path)
      end

      test 'a pull_request_files event with no files for a new head commit empties the stored file list' do
        normalize 'pull_request', pushed('a' * 40, at: '2026-12-04T10:00:00Z')
        normalize 'pull_request_files', head_files('a' * 40, %w[app/models/order.rb])

        normalize 'pull_request_files', head_files('b' * 40, [], at: '2026-12-05T10:00:00Z')

        assert_equal 0, PullRequestFile.count
      end

      test 'a pull_request_files event for an older head commit is ignored' do
        normalize 'pull_request', pushed('b' * 40, at: '2026-12-05T10:00:00Z')
        normalize 'pull_request_files', head_files('b' * 40, %w[app/models/order.rb])

        normalize 'pull_request_files', head_files('a' * 40, %w[app/models/old.rb])

        assert_equal ['app/models/order.rb'], PullRequestFile.pluck(:path)
      end

      test 'a pull_request_files event for a newer head arriving before its pull request event stores the files ' \
           'and moves the head' do
        normalize 'pull_request', pushed('a' * 40, at: '2026-12-04T10:00:00Z')
        normalize 'pull_request_files', head_files('a' * 40, %w[app/models/old.rb])

        normalize 'pull_request_files', head_files('b' * 40, %w[app/models/order.rb], at: '2026-12-05T10:00:00Z')

        assert_equal [['app/models/order.rb'], 'b' * 40], [PullRequestFile.pluck(:path), PullRequest.sole.head_sha]
      end

      test 'reprocessing a pull request whose branch carries no key of the Jira project clears the key stored before' do
        normalize 'pull_request', fixture('pull_request_merged')
        ProviderConnection.create!(provider: 'jira', settings: { 'project_key' => 'OAR' })

        normalize 'pull_request', fixture('pull_request_merged')

        assert_nil PullRequest.sole.jira_issue_key
      end

      test 'a pull request whose branch and title carry no issue key is stored without one' do
        payload = fixture('pull_request_opened')
        payload['pull_request'].merge!('title' => 'Show delivery estimate', 'head' => { 'ref' => 'delivery-estimate' })

        normalize 'pull_request', payload

        assert_equal ['Show delivery estimate', nil], PullRequest.sole.values_at(:title, :jira_issue_key)
      end

      test "a commits event after a pull request event leaves the pull request's issue key in place" do
        ProviderConnection.create!(provider: 'jira', settings: { 'project_key' => 'SHOP' })
        normalize 'pull_request', fixture('pull_request_merged')

        normalize 'pull_request_commits', fixture('pull_request_commits')

        assert_equal 'SHOP-123', PullRequest.sole.jira_issue_key
      end

      test 'an older pull request event processed after a newer one leaves the newer head commit in place' do
        newer = fixture('pull_request_opened')
        newer['pull_request']['updated_at'] = '2026-12-05T10:00:00Z'
        newer['pull_request']['head']['sha'] = 'b' * 40
        normalize 'pull_request', newer

        normalize 'pull_request', fixture('pull_request_opened')

        assert_equal ['b' * 40, Time.utc(2026, 12, 5, 10)], PullRequest.sole.values_at(:head_sha, :head_pushed_at)
      end

      test 'a later event with the same head commit does not move the time it was pushed' do
        normalize 'pull_request', fixture('pull_request_opened')
        later = fixture('pull_request_opened')
        later['pull_request']['updated_at'] = '2026-12-06T10:00:00Z'

        normalize 'pull_request', later

        assert_equal Time.utc(2026, 12, 4, 10), PullRequest.sole.head_pushed_at
      end

      test 'an earlier event with the same head commit processed after a later one moves its push time back' do
        later = fixture('pull_request_opened')
        later['pull_request']['updated_at'] = '2026-12-06T10:00:00Z'
        normalize 'pull_request', later

        normalize 'pull_request', fixture('pull_request_opened')

        assert_equal Time.utc(2026, 12, 4, 10), PullRequest.sole.head_pushed_at
      end

      test 'a commits event leaves the head commit and its push time alone' do
        normalize 'pull_request', fixture('pull_request_merged')

        normalize 'pull_request_commits', fixture('pull_request_commits')

        assert_equal ['6dcb09b5b57875f334f61aebed695e2e4193db5e', Time.utc(2026, 12, 3, 16)],
                     PullRequest.sole.values_at(:head_sha, :head_pushed_at)
      end

      test "a completed check run event stores that check's result for its head commit" do
        normalize 'check_run', fixture('check_run_completed')

        assert_equal [HEAD_SHA, 'check_run', 'test', 'failure', '4001001', Time.utc(2026, 12, 4, 10, 9, 30)],
                     CommitCheck.sole.values_at(:sha, :kind, :name, :state, :external_id, :reported_at)
      end

      test "a status event stores that context's state for its commit" do
        normalize 'status', fixture('status_failure')

        assert_equal [HEAD_SHA, 'status', 'ci/circleci: test', 'failure', Time.utc(2026, 12, 4, 10, 11)],
                     CommitCheck.sole.values_at(:sha, :kind, :name, :state, :reported_at)
      end

      test 'a polled commit checks event stores every check run and status it lists' do
        normalize 'commit_checks', fixture('commit_checks_polled')

        expected = [%w[check_run lint pending], %w[check_run test success], ['status', 'ci/circleci: test', 'pending']]

        assert_equal expected, CommitCheck.where(sha: HEAD_SHA).order(:kind, :name).pluck(:kind, :name, :state)
      end

      test 'a polled commit checks event with a queued check run stores the results that have a time' do
        payload = fixture('commit_checks_polled')
        payload['check_runs'] << { 'id' => 4_001_003, 'name' => 'deploy', 'status' => 'queued', 'conclusion' => nil,
                                   'started_at' => nil, 'completed_at' => nil }

        normalize 'commit_checks', payload

        assert_equal ['ci/circleci: test', 'lint', 'test'], CommitCheck.where(sha: HEAD_SHA).order(:name).pluck(:name)
      end

      test 'a check run event from another repository stores nothing' do
        payload = fixture('check_run_completed')
        payload['repository']['full_name'] = 'acme/other'

        normalize 'check_run', payload

        assert_equal 0, CommitCheck.count
      end

      test 'a successful deployment status in a deploy environment is stored as a production deploy ' \
           'of that environment' do
        deploy_from 'Production, api-production'

        normalize 'deployment_status', fixture('deployment_status_webhook')

        assert_equal ['github:8613270940', 'github', 'acme/shop', 'production', 'production', 'succeeded',
                      'e5bd3914e2e596debea16f433f57875b5b90bcd6', Time.utc(2026, 12, 8, 10, 7), false],
                     Deployment.sole.values_at(:external_id, :source, :repository, :service, :environment, :status,
                                               :commit_sha, :deployed_at, :is_rollback)
      end

      test 'a deployment status in another environment is ignored' do
        deploy_from 'api-production'

        assert_equal :ignored, normalize('deployment_status', fixture('deployment_status_webhook'))
        assert_equal 0, Deployment.count
      end

      test 'an in-progress deployment status is ignored' do
        deploy_from 'production'
        payload = fixture('deployment_status_webhook')
        payload['deployment_status']['state'] = 'in_progress'

        assert_equal :ignored, normalize('deployment_status', payload)
        assert_equal 0, Deployment.count
      end

      test 'a deployment whose payload says rollback is stored as a rollback' do
        deploy_from 'production'

        normalize 'deployment_status', deployment_with('rollback' => true)

        assert_predicate Deployment.sole, :is_rollback?
      end

      test 'a deployment whose payload is a JSON string is read' do
        deploy_from 'production'

        normalize 'deployment_status', deployment_with('{"rollback": true}')

        assert_predicate Deployment.sole, :is_rollback?
      end

      test 'a deployment whose payload is a string that is not JSON is stored as a deploy, not a rollback' do
        deploy_from 'production'

        normalize 'deployment_status', deployment_with('rollback of v41')

        assert_not_predicate Deployment.sole, :is_rollback?
      end

      private

      def deploy_from(environments)
        ProviderConnection.for('github').update!(settings: { 'repo' => 'acme/shop',
                                                             'deploy_environments' => environments })
      end

      def deployment_with(payload)
        fixture('deployment_status_webhook').tap { it['deployment']['payload'] = payload }
      end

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

      def pushed(sha, at:)
        fixture('pull_request_opened').tap do |payload|
          payload['pull_request']['head']['sha'] = sha
          payload['pull_request']['updated_at'] = at
        end
      end

      def head_files(sha, paths, at: nil)
        pull_request = fixture('pull_request_opened')['pull_request']
                       .slice('id', 'number').merge('head_sha' => sha, 'updated_at' => at)
        { 'pull_request' => pull_request,
          'files' => paths.map { { 'filename' => it, 'additions' => 10, 'deletions' => 0 } } }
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
