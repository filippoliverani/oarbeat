# frozen_string_literal: true

module Providers
  module Github
    class Normalizer < BaseNormalizer # rubocop:disable Metrics/ClassLength -- one normalizer for every GitHub event type; the CI row builders live in CommitCheckRows
      NEWER_HEAD_OR_EARLIER_PUSH = <<~SQL.squish
        (head_sha IS DISTINCT FROM :sha AND (head_pushed_at IS NULL OR head_pushed_at < :at))
        OR (head_sha = :sha AND head_pushed_at > :at)
      SQL

      DEPLOY_RESULTS = { 'success' => 'succeeded', 'failure' => 'failed', 'error' => 'failed' }.freeze

      handle 'pull_request', with: :pull_request
      handle 'pull_request_review', with: :pull_request_review
      handle 'pull_request_commits', with: :pull_request_commits
      handle 'deployment_commits', with: :deployment_commits
      handle 'pull_request_files', with: :pull_request_files
      handle 'check_run', with: :check_run
      handle 'status', with: :commit_status
      handle 'commit_checks', with: :commit_checks
      handle 'deployment_status', with: :deployment_status

      def call(event)
        full_name = event.payload.dig('repository', 'full_name')
        @repository = ProviderConnection.repository_named(full_name)
        return :ignored if full_name.present? && @repository.nil?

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
        head_sha = payload.dig('pull_request', 'head_sha')
        record_head(pull_request, head_sha, payload.dig('pull_request', 'updated_at'))
        return :ignored if stale_head?(pull_request, head_sha)

        rows = payload['files'].map do |file|
          { pull_request_id: pull_request.id, path: file['filename'], additions: file['additions'].to_i,
            deletions: file['deletions'].to_i }
        end
        store_files(pull_request, rows, replace: head_sha.present?)
      end

      def store_files(pull_request, rows, replace:)
        PullRequestFile.transaction do
          pull_request.pull_request_files.where.not(path: rows.pluck(:path)).delete_all if replace
          PullRequestFile.upsert_all(rows, unique_by: %i[pull_request_id path]) if rows.any? # rubocop:disable Rails/SkipsModelValidations -- one statement per PR's file list
        end
      end

      def stale_head?(pull_request, head_sha)
        return false if head_sha.blank?

        stored_head = PullRequest.where(id: pull_request.id).pick(:head_sha)
        stored_head.present? && stored_head != head_sha
      end

      def deployment_commits(payload)
        deployment = Deployment.find_by!(external_id: payload['deployment_external_id'])
        shas = payload['commits'].map { |commit| upsert_commit(commit).sha }
        Commit.where(sha: shas)
              .where('deployment_id IS NULL OR deployment_id IN (SELECT id FROM deployments WHERE deployed_at > ?)',
                     deployment.deployed_at)
              .update_all(deployment_id: deployment.id) # rubocop:disable Rails/SkipsModelValidations -- one statement links the whole range
      end

      def deployment_status(payload)
        deployment, deployment_status = payload.values_at('deployment', 'deployment_status')
        status = DEPLOY_RESULTS[deployment_status['state']]
        return :ignored unless status && deploy_environment?(deployment['environment'])

        Deployment.record!(
          source: 'github', id: deployment['id'], repository: @repository, service: deployment['environment'],
          status:, commit_sha: deployment['sha'], deployed_at: deployment_status['created_at'],
          is_rollback: rollback?(deployment), description: deployment['description']
        )
      end

      def deploy_environment?(name)
        connection.setting_list('deploy_environments').any? { it.casecmp?(name) }
      end

      def rollback?(deployment)
        payload = deployment['payload']
        payload = JSON.parse(payload) if payload.is_a?(String)
        payload.is_a?(Hash) && payload['rollback'] == true
      rescue JSON::ParserError
        false
      end

      def check_run(payload)
        run = payload.fetch('check_run')
        return :ignored unless run['completed_at'] || run['started_at']

        CommitCheck.record([CommitCheckRows.check_run(run, run['head_sha'])])
      end

      def commit_status(payload)
        CommitCheck.record([CommitCheckRows.status(payload, payload['sha'])])
      end

      def commit_checks(payload)
        sha = payload['sha']
        CommitCheck.record(Array(payload['check_runs']).map { CommitCheckRows.check_run(it, sha) } +
                           Array(payload['statuses']).map { CommitCheckRows.status(it, sha) })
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
        attributes = pull_request_attributes(pull_request)
        record = upsert(PullRequest, attributes, unique_by: :external_id) # rubocop:disable Rails/SkipsModelValidations -- BaseNormalizer#upsert
        clear_removed_issue_key(record, pull_request, attributes[:jira_issue_key])
        record_head(record, pull_request.dig('head', 'sha'), pull_request['updated_at'])
        record
      end

      def record_head(record, sha, at)
        return if sha.blank? || at.blank?

        PullRequest.where(id: record.id).where(NEWER_HEAD_OR_EARLIER_PUSH, sha:, at:)
                   .update_all(head_sha: sha, head_pushed_at: at) # rubocop:disable Rails/SkipsModelValidations -- one guarded statement orders head commits whatever the processing order
      end

      def clear_removed_issue_key(record, pull_request, extracted_key)
        return unless pull_request.key?('head') || pull_request.key?('title')
        return if extracted_key || record.jira_issue_key.nil?

        record.update_columns(jira_issue_key: nil) # rubocop:disable Rails/SkipsModelValidations -- a PR that lost its key must lose it, which upsert drops
      end

      def pull_request_attributes(pull_request) # rubocop:disable Metrics/MethodLength, Metrics/AbcSize -- one entry per mapped column
        merged_at = pull_request['merged_at']
        head_branch = pull_request.dig('head', 'ref')
        {
          external_id: pull_request['id'].to_s, repository: @repository, number: pull_request['number'],
          title: pull_request['title'], author: pull_request.dig('user', 'login'),
          state: merged_at ? 'merged' : pull_request['state'], head_branch:,
          merge_commit_sha: (pull_request['merge_commit_sha'] if merged_at), merged_at:,
          additions: pull_request['additions'], deletions: pull_request['deletions'],
          changed_files: pull_request['changed_files'], opened_at: pull_request['created_at'],
          draft: pull_request['draft'], labels: pull_request['labels']&.pluck('name'),
          jira_issue_key: PullRequest.extract_jira_issue_key(head_branch, pull_request['title'],
                                                             project_key: jira_project_key)
        }
      end

      def jira_project_key
        @jira_project_key ||= ProviderConnection.for('jira').setting('project_key')
      end
    end
  end
end
