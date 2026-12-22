# frozen_string_literal: true

module Providers
  module Deploys
    class Normalizer < BaseNormalizer
      class UnsupportedVersion < StandardError; end

      COMMIT_SHA = /\A\h{40}\z/
      STATUSES = %w[succeeded failed].freeze

      handle 'deploy', with: :deploy

      def self.deploy_key(payload)
        payload.values_at('repository', 'service', 'id').compact_blank.join(':')
      end

      private

      def deploy(payload)
        version = payload.fetch('version', 1)
        raise UnsupportedVersion, "deploy version #{version.inspect}" unless version == 1
        return :ignored unless production?(payload['environment'])

        Deployment.record!(source: 'deploys', id: self.class.deploy_key(payload), repository: payload['repository'],
                           **deployment_attributes(payload))
        connection.update!(last_synced_at: Time.current)
      end

      def production?(environment)
        environment.blank? ||
          environment.to_s.casecmp?(connection.setting('production_environment', Deployment::PRODUCTION))
      end

      def deployment_attributes(payload)
        {
          service: payload['service'].presence, status: status(payload['status']),
          commit_sha: commit_sha(payload['commit_sha'].to_s), deployed_at: Time.iso8601(payload['deployed_at']),
          is_rollback: payload['rollback'] == true, description: payload['description']
        }
      end

      def status(status)
        raise ArgumentError, "status must be #{STATUSES.join(' or ')}" unless STATUSES.include?(status)

        status
      end

      def commit_sha(sha)
        raise ArgumentError, 'commit_sha must be the full 40-character commit SHA' unless COMMIT_SHA.match?(sha)

        sha.downcase
      end
    end
  end
end
