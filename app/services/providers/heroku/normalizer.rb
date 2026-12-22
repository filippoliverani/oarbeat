# frozen_string_literal: true

module Providers
  module Heroku
    class Normalizer < BaseNormalizer
      CODE_RELEASE = /\A(Deploy |Promote |Rollback to v\d+)/
      ROLLBACK = /\ARollback to v\d+/

      handle 'release:create', with: :release
      handle 'release:update', with: :release
      handle 'release:polled', with: :release

      private

      def release(payload)
        release = payload['data']
        app = release.dig('app', 'name')
        return :ignored unless CODE_RELEASE.match?(release['description']) && apps.include?(app)

        deployment = Deployment.record!(source: 'heroku', id: release['id'], repository: apps.repository_for(app),
                                        **deployment_attributes(release, payload['slug_commit']))
        FetchReleaseCommitJob.perform_later(deployment) if commit_unread?(deployment, payload)
      end

      def apps
        @apps ||= Apps.new(connection)
      end

      def commit_unread?(deployment, payload)
        !payload.key?('slug_commit') && deployment.status == 'succeeded' && deployment.commit_sha.nil?
      end

      def deployment_attributes(release, commit_sha)
        {
          service: release.dig('app', 'name'), version: release['version'], status: release['status'],
          description: release['description'], is_rollback: ROLLBACK.match?(release['description']),
          deployed_at: release['created_at'], commit_sha:
        }
      end
    end
  end
end
