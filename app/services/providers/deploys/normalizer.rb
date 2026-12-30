# frozen_string_literal: true

module Providers
  module Deploys
    class Normalizer < BaseNormalizer
      class UnsupportedVersion < StandardError; end

      handle 'deploy', with: :deploy

      private

      def deploy(payload)
        deploy = DeployPayload.new(payload)
        version = deploy.version
        raise UnsupportedVersion, "deploy version #{version.inspect}" unless version == 1
        return :ignored unless production?(deploy.environment)

        Deployment.record!(source: 'deploys', **deploy.attributes)
        connection.update!(last_synced_at: Time.current)
      end

      def production?(environment)
        environment.nil? || production_environment.casecmp?(environment)
      end

      def production_environment
        connection.setting('production_environment', Deployment::PRODUCTION)
      end
    end
  end
end
