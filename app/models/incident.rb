# frozen_string_literal: true

class Incident < ApplicationRecord
  belongs_to :deployment, optional: true

  scope :in_repository, lambda { |name|
    name ? where(deployment_id: Deployment.in_repository(name).select(:id)) : all
  }
  scope :resolved, -> { where.not(resolved_at: nil).where.not(triggered_at: nil) }
  scope :open, -> { where(resolved_at: nil).where.not(triggered_at: nil) }

  def link_to(latest)
    latest && latest.id != deployment_id && update!(deployment: latest)
  end

  def minutes_to_restore
    return unless resolved_at && triggered_at

    (resolved_at - triggered_at) / 60
  end
end
