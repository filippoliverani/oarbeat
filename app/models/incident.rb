# frozen_string_literal: true

class Incident < ApplicationRecord
  belongs_to :deployment, optional: true

  scope :resolved, -> { where.not(resolved_at: nil).where.not(triggered_at: nil) }
  scope :open, -> { where(resolved_at: nil).where.not(triggered_at: nil) }

  def minutes_to_restore
    return unless resolved_at && triggered_at

    (resolved_at - triggered_at) / 60
  end
end
