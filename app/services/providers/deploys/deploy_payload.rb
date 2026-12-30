# frozen_string_literal: true

module Providers
  module Deploys
    class DeployPayload
      COMMIT_SHA = /\A\h{40}\z/
      STATUSES = %w[succeeded failed].freeze

      def initialize(payload)
        @payload = payload
      end

      def version
        payload.fetch('version', 1)
      end

      def environment
        payload['environment'].presence&.to_s
      end

      def key
        payload.values_at('repository', 'service', 'id').compact_blank.join(':')
      end

      def attributes
        {
          id: key, repository: payload['repository'], service: payload['service'].presence, status:, commit_sha:,
          deployed_at: Time.iso8601(payload['deployed_at']), is_rollback: payload['rollback'] == true,
          description: payload['description']
        }
      end

      private

      attr_reader :payload

      def status
        status = payload['status']
        raise ArgumentError, "status must be #{STATUSES.join(' or ')}" unless STATUSES.include?(status)

        status
      end

      def commit_sha
        sha = payload['commit_sha'].to_s
        raise ArgumentError, 'commit_sha must be the full 40-character commit SHA' unless COMMIT_SHA.match?(sha)

        sha.downcase
      end
    end
  end
end
