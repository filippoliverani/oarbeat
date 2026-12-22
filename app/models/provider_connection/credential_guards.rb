# frozen_string_literal: true

class ProviderConnection
  module CredentialGuards
    extend ActiveSupport::Concern

    HOST_SETTINGS = { 'datadog' => 'site', 'jira' => 'site_url' }.freeze
    DATADOG_SITES = %w[
      datadoghq.com us3.datadoghq.com us5.datadoghq.com datadoghq.eu ap1.datadoghq.com ap2.datadoghq.com
      uk1.datadoghq.com ddog-gov.com us2.ddog-gov.com
    ].freeze
    JIRA_SITE_URL = %r{\Ahttps://[a-z0-9-]+\.atlassian\.net/?\z}i

    WEBHOOK_CREDENTIALS = %w[webhook_secret webhook_token].freeze
    SHORTEST_WEBHOOK_CREDENTIAL = 16

    included do
      validate :host_belongs_to_provider, if: :settings_changed?
      validate :new_webhook_credentials_are_long_enough, if: :credentials_changed?
    end

    def host_error
      case provider
      when 'datadog' then datadog_site_error
      when 'jira' then jira_site_url_error
      end
    end

    private

    def credentials_for_host
      host_changed? ? credentials.slice(*WEBHOOK_CREDENTIALS) : credentials
    end

    def host_changed?
      HOST_SETTINGS.key?(provider) && host_in(settings) != host_in(settings_in_database)
    end

    def host_in(settings)
      host = settings[HOST_SETTINGS[provider]].presence
      host ||= Providers::Datadog::Client::DEFAULT_SITE if provider == 'datadog'
      host.to_s.downcase.chomp('/')
    end

    def datadog_site_error
      return if DATADOG_SITES.include?(setting('site', Providers::Datadog::Client::DEFAULT_SITE))

      "The Datadog site must be one of Datadog's own, for example datadoghq.com or datadoghq.eu"
    end

    def jira_site_url_error
      url = setting('site_url').to_s
      return 'The Jira site URL must start with https://' unless url.match?(%r{\Ahttps://}i)
      return if url.match?(JIRA_SITE_URL)

      'The Jira site URL must be an atlassian.net address, for example https://acme.atlassian.net'
    end

    def host_belongs_to_provider
      key = HOST_SETTINGS[provider]
      errors.add(key, host_error) if key && setting(key) && host_error
    end

    def new_webhook_credentials_are_long_enough
      WEBHOOK_CREDENTIALS.each do |key|
        value = credential(key)
        next if value.blank? || value == credentials_in_database[key] || value.length >= SHORTEST_WEBHOOK_CREDENTIAL

        errors.add(key, "Use at least #{SHORTEST_WEBHOOK_CREDENTIAL} characters")
      end
    end
  end
end
