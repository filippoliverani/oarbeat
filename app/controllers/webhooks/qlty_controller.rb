# frozen_string_literal: true

module Webhooks
  class QltyController < BaseController
    FIELDS = %w[repository commit_sha branch analyzed_at].freeze

    private

    def provider = 'qlty'

    def signature_valid?(_raw_body) = token_valid?

    def parse_payload(raw)
      return super&.except('smells') unless request.media_type == 'multipart/form-data'

      Providers::Qlty::CliOutput.new(metrics: part('metrics'), smells: part('smells'))
                                .to_report(**request.request_parameters.slice(*FIELDS).symbolize_keys)
    rescue JSON::ParserError, KeyError, TypeError, ArgumentError, NoMethodError
      nil
    end

    def part(name)
      value = request.request_parameters.fetch(name)
      text = case value
             when ActionDispatch::Http::UploadedFile then value.read
             else value
             end
      JSON.parse(text)
    end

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
