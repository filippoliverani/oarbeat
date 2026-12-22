# frozen_string_literal: true

class ProviderEvent < ApplicationRecord
  RETENTION = 90.days

  scope :unprocessed, -> { where(processed_at: nil) }
  scope :failed, -> { unprocessed.where.not(error_message: nil) }
  scope :recent, -> { where(created_at: 24.hours.ago..) }
  scope :expired, -> { where.not(processed_at: nil).where(error_message: nil, created_at: ...RETENTION.ago) }

  def self.ingest(provider:, event_type:, external_id:, payload:, occurred_at: Time.current)
    inserted = insert( # rubocop:disable Rails/SkipsModelValidations -- insert-or-ignore on the unique index
      { provider:, event_type:, external_id:, payload:, occurred_at: },
      unique_by: %i[provider external_id], returning: :id
    ).first
    return unless inserted

    find(inserted['id']).tap { |event| ProcessProviderEventJob.perform_later(event) }
  end

  def processed!
    update!(processed_at: Time.current, error_message: nil)
  end

  def failed!(error)
    update!(error_message: "#{error.class}: #{error.message}")
  end
end
