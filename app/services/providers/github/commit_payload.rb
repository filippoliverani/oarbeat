# frozen_string_literal: true

module Providers
  module Github
    class CommitPayload
      def initialize(commit)
        @commit = commit
      end

      def attributes
        { sha: commit['sha'], message: commit.dig('commit', 'message'), author:,
          authored_at: commit.dig('commit', 'author', 'date') }
      end

      private

      attr_reader :commit

      def author
        commit.dig('author', 'login') || commit.dig('commit', 'author', 'name')
      end
    end
  end
end
