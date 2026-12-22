# frozen_string_literal: true

class Issue < ApplicationRecord
  DEFAULT_IN_PROGRESS_STATUSES = ['In Progress'].freeze

  has_many :status_changes, class_name: 'IssueStatusChange', dependent: :delete_all

  scope :in_progress, -> { where('LOWER(issues.status) IN (?)', in_progress_statuses.map(&:downcase)) }
  scope :with_pull_requests, lambda { |attribution: nil, repository: nil|
    conditions = { attribution:, repository: }.compact
    conditions.any? ? where(external_id: PullRequest.where(conditions).select(:jira_issue_key)) : all
  }

  def self.in_progress_statuses
    ProviderConnection.for('jira').setting_list('in_progress_statuses', DEFAULT_IN_PROGRESS_STATUSES)
  end
end
