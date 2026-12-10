# frozen_string_literal: true

module Providers
  module Github
    class Normalizer < BaseNormalizer
      handle 'pull_request', with: :pull_request
      handle 'pull_request_review', with: :pull_request_review
      handle 'pull_request_commits', with: :pull_request_commits
      handle 'deployment_commits', with: :deployment_commits
      handle 'pull_request_files', with: :pull_request_files

      def call(event)
        return :ignored if foreign_repository?(event.payload)

        super
      end

      private

      def pull_request(payload)
        pull_request = upsert_pull_request(payload['pull_request'])
        pull_request.refresh_review_stats!
        AttributionClassifier.new.apply(pull_request)
      end

      def pull_request_review(payload)
        pull_request = upsert_pull_request(payload['pull_request'])
        review = payload['review']
        return :ignored if review['state'].casecmp?('pending')

        upsert(PrReview, review_attributes(review, pull_request), unique_by: :external_id) # rubocop:disable Rails/SkipsModelValidations -- BaseNormalizer#upsert
        pull_request.refresh_review_stats!
      end

      def review_attributes(review, pull_request)
        {
          external_id: review['id'].to_s, pull_request_id: pull_request.id, reviewer: review.dig('user', 'login'),
          state: review['state'].downcase, commit_sha: review['commit_id'], submitted_at: review['submitted_at']
        }
      end

      def pull_request_commits(payload)
        pull_request = upsert_pull_request(payload['pull_request'])
        payload['commits'].each { |commit| upsert_commit(commit, pull_request_id: pull_request.id) }
        pull_request.refresh_first_commit_at!
        AttributionClassifier.new.apply(pull_request)
      end

      def pull_request_files(payload)
        pull_request = upsert_pull_request(payload['pull_request'])
        rows = payload['files'].map do |file|
          { pull_request_id: pull_request.id, path: file['filename'], additions: file['additions'].to_i,
            deletions: file['deletions'].to_i }
        end
        PullRequestFile.upsert_all(rows, unique_by: %i[pull_request_id path]) if rows.any? # rubocop:disable Rails/SkipsModelValidations -- one statement per PR's file list
      end

      def deployment_commits(payload)
        deployment = Deployment.find_by!(external_id: payload['deployment_external_id'])
        shas = payload['commits'].map { |commit| upsert_commit(commit).sha }
        Commit.where(sha: shas)
              .where('deployment_id IS NULL OR deployment_id IN (SELECT id FROM deployments WHERE deployed_at > ?)',
                     deployment.deployed_at)
              .update_all(deployment_id: deployment.id) # rubocop:disable Rails/SkipsModelValidations -- one statement links the whole range
      end

      def upsert_commit(commit, pull_request_id: nil)
        attributes = {
          sha: commit['sha'], pull_request_id:, message: commit.dig('commit', 'message'),
          author: commit.dig('author', 'login') || commit.dig('commit', 'author', 'name'),
          authored_at: commit.dig('commit', 'author', 'date')
        }
        upsert(Commit, attributes, unique_by: :sha) # rubocop:disable Rails/SkipsModelValidations -- BaseNormalizer#upsert
      end

      def upsert_pull_request(pull_request)
        upsert(PullRequest, pull_request_attributes(pull_request), unique_by: :external_id) # rubocop:disable Rails/SkipsModelValidations -- BaseNormalizer#upsert
      end

      def pull_request_attributes(pull_request) # rubocop:disable Metrics/MethodLength, Metrics/AbcSize -- one entry per mapped column
        merged_at = pull_request['merged_at']
        head_branch = pull_request.dig('head', 'ref')
        {
          external_id: pull_request['id'].to_s, number: pull_request['number'], title: pull_request['title'],
          author: pull_request.dig('user', 'login'), state: merged_at ? 'merged' : pull_request['state'], head_branch:,
          merge_commit_sha: (pull_request['merge_commit_sha'] if merged_at), merged_at:,
          additions: pull_request['additions'], deletions: pull_request['deletions'],
          changed_files: pull_request['changed_files'], opened_at: pull_request['created_at'],
          draft: pull_request['draft'], labels: pull_request['labels']&.pluck('name'),
          jira_issue_key: PullRequest.extract_jira_issue_key(head_branch, pull_request['title'])
        }
      end

      def foreign_repository?(payload)
        full_name = payload.dig('repository', 'full_name')
        full_name.present? && full_name != connection.setting('repo')
      end
    end
  end
end
