# frozen_string_literal: true

module Providers
  module Github
    module CommitCheckRows
      def self.check_run(run, sha)
        { sha:, kind: 'check_run', name: run['name'],
          state: CommitCheck.state_for_check_run(run['status'], run['conclusion']),
          external_id: run['id'].to_s, reported_at: run['completed_at'] || run['started_at'] }
      end

      def self.status(status, sha)
        { sha:, kind: 'status', name: status['context'], state: CommitCheck.state_for_status(status['state']),
          external_id: status['id'].to_s, reported_at: status['updated_at'] }
      end
    end
  end
end
