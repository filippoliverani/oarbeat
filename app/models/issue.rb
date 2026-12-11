# frozen_string_literal: true

class Issue < ApplicationRecord
  DEFAULT_IN_PROGRESS_STATUSES = 'In Progress'

  def self.in_progress_statuses
    ProviderConnection.for('jira').setting('in_progress_statuses', DEFAULT_IN_PROGRESS_STATUSES).split(',').map(&:strip)
  end
end
