# frozen_string_literal: true

module Providers
  module Github
    class DeploymentStatusPayload
      RESULTS = { 'success' => 'succeeded', 'failure' => 'failed', 'error' => 'failed' }.freeze

      def initialize(payload)
        @deployment, @deployment_status = payload.values_at('deployment', 'deployment_status')
      end

      def result
        RESULTS[deployment_status['state']]
      end

      def environment
        deployment['environment']
      end

      def attributes
        { id: deployment['id'], service: environment, status: result, commit_sha: deployment['sha'],
          deployed_at: deployment_status['created_at'], is_rollback: rollback?,
          description: deployment['description'] }
      end

      private

      attr_reader :deployment, :deployment_status

      def rollback?
        custom_payload.is_a?(Hash) && custom_payload['rollback'] == true
      end

      def custom_payload
        payload = deployment['payload']
        payload.is_a?(String) ? JSON.parse(payload) : payload
      rescue JSON::ParserError
        nil
      end
    end
  end
end
