# frozen_string_literal: true

module Webhooks
  class QltyController < BaseController
    private

    def provider = 'qlty'

    def signature_valid?(_raw_body) = token_valid?

    def event_attributes(payload)
      repository, commit_sha = payload.values_at('repository', 'commit_sha')
      return {} if repository.blank? || commit_sha.blank?

      {
        event_type: 'report',
        external_id: "#{repository}@#{commit_sha}",
        occurred_at: Time.iso8601(payload.fetch('analyzed_at'))
      }
    end
  end
end
