# frozen_string_literal: true

module Settings
  class ProviderConnectionsController < ApplicationController
    before_action :set_connection, except: :index

    def index
      connections = ProviderConnection.where(provider: ProviderConnection::PROVIDERS).index_by(&:provider)

      @connections = ProviderConnection::PROVIDERS.map { connections[it] || ProviderConnection.new(provider: it) }
      @recent_counts = ProviderEvent.recent.group(:provider).count
      @failed_counts = ProviderEvent.failed.group(:provider).count
      @unprocessed_counts = ProviderEvent.unprocessed.group(:provider).count
    end

    def edit; end

    def update
      @connection.assign_credentials(connection_params.fetch(:credentials, {}))
      @connection.assign_attributes(enabled: connection_params[:enabled], settings: merged_settings)
      @connection.save!

      redirect_to settings_provider_connections_path, notice: "#{provider_name} connection saved."
    end

    def test
      client = Providers.client_for(@connection)
      client&.verify
      render_test_result(client ? :connected : :no_client)
    rescue Providers::ApiError, Providers::Http::Error => e
      render_test_result(:failed, e)
    end

    def replay
      scope = params[:scope] == 'all' ? 'all' : 'unprocessed'
      ReplayProviderEventsJob.perform_later(@connection.provider, scope)

      redirect_to settings_provider_connections_path, notice: replay_notice(scope)
    end

    private

    def set_connection
      return head :not_found unless ProviderConnection::PROVIDERS.include?(params[:provider])

      @connection = ProviderConnection.for(params[:provider])
    end

    def connection_params
      @connection_params ||= params.expect(
        provider_connection: [
          :enabled,
          { credentials: ProviderConnection::CREDENTIAL_KEYS.fetch(@connection.provider),
            settings: ProviderConnection::SETTING_KEYS.fetch(@connection.provider) }
        ]
      )
    end

    def provider_name
      t("providers.#{@connection.provider}")
    end

    def merged_settings
      @connection.settings.merge(connection_params.fetch(:settings, {}).to_h)
    end

    def replay_notice(scope)
      scope == 'all' ? "Reprocessing all #{provider_name} events." : "Replaying unprocessed #{provider_name} events."
    end

    def render_test_result(outcome, error = nil)
      render partial: 'test_result', locals: { provider: @connection.provider, outcome:, error: }
    end
  end
end
