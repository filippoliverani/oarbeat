# frozen_string_literal: true

class IssueStatusChange < ApplicationRecord
  RETURNS_TO_EARLIER_STATUS = <<~SQL.squish
    EXISTS (
      SELECT 1 FROM issue_status_changes earlier
      WHERE earlier.issue_id = issue_status_changes.issue_id
        AND earlier.changed_at < issue_status_changes.changed_at
        AND LOWER(issue_status_changes.to_status) IN (LOWER(earlier.to_status), LOWER(earlier.from_status))
    )
  SQL

  belongs_to :issue

  scope :bounces, -> { where(RETURNS_TO_EARLIER_STATUS) }
end
