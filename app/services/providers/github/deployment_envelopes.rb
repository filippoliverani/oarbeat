# frozen_string_literal: true

module Providers
  module Github
    class DeploymentEnvelopes
      # GitHub cannot list deployments by update time, so each poll reads again the ones still settling.
      SETTLE_WINDOW = 1.day

      def initialize(client:, seen:)
        @client = client
        @seen = seen
      end

      def page(environment:, page:, since:)
        deployments = client.deployments(environment:, page:)
                            .take_while { Time.iso8601(it['created_at']) >= since - SETTLE_WINDOW }
        [deployments.filter_map { envelope(it) }, deployments.size == Client::PER_PAGE]
      end

      private

      attr_reader :client, :seen

      def envelope(deployment)
        return unless (status = result_status(deployment))

        external_id = "poll:deployment_status:#{status['id']}"
        return if seen.call(external_id)

        { event_type: 'deployment_status', external_id:, occurred_at: status['created_at'],
          payload: { 'deployment' => deployment, 'deployment_status' => status } }
      end

      # The newest status is often `inactive`, which GitHub adds when a later deployment succeeds.
      def result_status(deployment)
        client.deployment_statuses(deployment['id']).find { DeploymentStatusPayload::RESULTS.key?(it['state']) }
      end
    end
  end
end
