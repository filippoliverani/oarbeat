# frozen_string_literal: true

module Providers
  module Jira
    class IssueEnvelope
      def initialize(issue, client:, seen:)
        @issue = issue
        @client = client
        @seen = seen
      end

      def call
        return if seen.call(external_id)

        {
          event_type: 'issue:polled', external_id:, occurred_at: updated_at,
          payload: { 'issue' => issue, 'changelog' => client.changelog(issue['key']) }
        }
      end

      private

      attr_reader :client, :issue, :seen

      def external_id
        "poll:issue:#{issue['id']}:#{updated_at}"
      end

      def updated_at
        issue.dig('fields', 'updated')
      end
    end
  end
end
