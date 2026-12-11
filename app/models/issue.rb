# frozen_string_literal: true

class Issue < ApplicationRecord
  DEFAULT_IN_PROGRESS_STATUSES = 'In Progress'

  has_many :status_changes, class_name: 'IssueStatusChange', dependent: :delete_all

  scope :in_progress, -> { where('LOWER(issues.status) IN (?)', in_progress_statuses.map(&:downcase)) }
  scope :with_attribution, lambda { |attribution|
    attribution ? where(external_id: PullRequest.where(attribution:).select(:jira_issue_key)) : all
  }

  def self.in_progress_statuses
    ProviderConnection.for('jira').setting('in_progress_statuses', DEFAULT_IN_PROGRESS_STATUSES).split(',').map(&:strip)
  end
end
