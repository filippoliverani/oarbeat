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
        return :ignored unless CODE_RELEASE.match?(release['description'])

        upsert(Deployment, deployment_attributes(release, payload['slug_commit']), unique_by: :external_id) # rubocop:disable Rails/SkipsModelValidations -- BaseNormalizer#upsert
          .tap { IncidentCorrelator.call }
      end

      def deployment_attributes(release, commit_sha)
        {
          external_id: release['id'], version: release['version'], status: release['status'],
          description: release['description'], is_rollback: ROLLBACK.match?(release['description']),
          deployed_at: release['created_at'], environment: connection.setting('environment', 'production'), commit_sha:
        }
      end
    end
  end
end
