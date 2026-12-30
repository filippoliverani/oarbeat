# frozen_string_literal: true

module Providers
  module Jira
    class Poller < BasePoller
      def each_page(since:, cursor: nil)
        cursor ||= { 'jql' => updated_since(since) }
        loop do
          issues, token = client.search(jql: cursor['jql'], next_page_token: cursor['token'])
          cursor = cursor.merge('token' => token)
          yield issue_envelopes(issues), (cursor if token)
          break unless token
        end
      end

      private

      def updated_since(since)
        minutes = ((Time.current - since) / 60).ceil
        %(project = "#{connection.setting('project_key')}" AND updated >= "-#{minutes}m" ORDER BY updated ASC)
      end

      def issue_envelopes(issues)
        issues.filter_map { IssueEnvelope.new(it, client:, seen: method(:seen?)).call }
      end
    end
  end
end
