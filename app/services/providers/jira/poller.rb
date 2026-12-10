# frozen_string_literal: true

module Providers
  module Jira
    class Poller < BasePoller
      def each_page(since:, cursor: nil)
        cursor ||= { 'jql' => updated_since(since) }
        loop do
          issues, token = client.search(jql: cursor['jql'], next_page_token: cursor['token'])
          cursor = cursor.merge('token' => token)
          yield issues.filter_map { issue_envelope(it) }, (cursor if token)
          break unless token
        end
      end

      private

      def updated_since(since)
        minutes = ((Time.current - since) / 60).ceil
        %(project = "#{connection.setting('project_key')}" AND updated >= "-#{minutes}m" ORDER BY updated ASC)
      end

      def issue_envelope(issue)
        updated = issue.dig('fields', 'updated')
        external_id = "poll:issue:#{issue['id']}:#{updated}"
        return if seen?(external_id)

        {
          event_type: 'issue:polled', external_id:, occurred_at: updated,
          payload: { 'issue' => issue, 'changelog' => client.changelog(issue['key']) }
        }
      end
    end
  end
end
