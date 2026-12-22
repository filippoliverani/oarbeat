# frozen_string_literal: true

module Webhooks
  class BaseController < ActionController::API
    TOKEN_HEADER = 'X-Oarbeat-Token'

    def create
      return head :not_found unless connection

      raw = request.raw_post
      return head :unauthorized unless signature_valid?(raw)
      return head :bad_request unless (payload = parse_payload(raw))
      return head :bad_request unless (attributes = event_attributes_from(payload))

      ProviderEvent.ingest(provider:, payload:, **attributes)
      head :accepted
    end

    private

    def process_action(*)
      request.filtered_parameters.clear
      super
    end

    def connection
      return @connection if defined?(@connection)

      @connection = ProviderConnection.find_by(provider:, enabled: true)
    end

    def token_valid?
      token = connection.credential('webhook_token')
      given = request.headers[TOKEN_HEADER]
      return false if token.blank? || given.blank?

      ActiveSupport::SecurityUtils.secure_compare(given, token)
    end

    def hmac_valid?(secret:, body:, given:, encoding: :hex, prefix: '', digest: 'sha256') # rubocop:disable Metrics/ParameterLists -- one keyword per signing scheme variable
      return false if secret.blank? || given.blank?

      ActiveSupport::SecurityUtils.secure_compare("#{prefix}#{hmac(secret, body, encoding, digest)}", given)
    end

    def hmac(secret, body, encoding, digest)
      case encoding
      when :hex then OpenSSL::HMAC.hexdigest(digest, secret, body)
      when :base64 then Base64.strict_encode64(OpenSSL::HMAC.digest(digest, secret, body))
      else raise ArgumentError, "unknown HMAC encoding: #{encoding.inspect}"
      end
    end

    def parse_payload(raw)
      payload = JSON.parse(raw)
      payload if payload.is_a?(Hash)
    rescue JSON::ParserError
      nil
    end

    def event_attributes_from(payload)
      attributes = event_attributes(payload)
      attributes if attributes.values_at(:event_type, :external_id).all?(&:present?)
    rescue KeyError, ArgumentError, TypeError
      nil
    end
  end
end
