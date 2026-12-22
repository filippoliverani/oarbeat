# frozen_string_literal: true

module Settings
  class ProviderConnectionsController < BaseController
    before_action :set_connection, except: :index
    before_action :require_syncable_connection, only: %i[sync backfill]

    def index
      connections = ProviderConnection.where(provider: ProviderConnection::PROVIDERS).index_by(&:provider)

      @connections = ProviderConnection::PROVIDERS.map { connections[it] || ProviderConnection.new(provider: it) }
      @recent_counts = ProviderEvent.recent.group(:provider).count
      @failed_counts = ProviderEvent.failed.group(:provider).count
      @unprocessed_counts = ProviderEvent.unprocessed.group(:provider).count
      @stored_records = stored_records
    end

    def edit; end

    def update
      @connection.assign_credentials(connection_params.fetch(:credentials, {}))
      @connection.assign_attributes(enabled: connection_params[:enabled], settings: merged_settings)
      return render_unsaved unless @connection.save

      RefreshReviewStatsJob.perform_later if excluded_logins_changed?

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

    def sync
      return redirect_to(settings_provider_connections_path, notice: t('.skipped')) if @connection.backfilling?

      PollProviderJob.perform_later(@connection.provider)
      redirect_to settings_provider_connections_path, notice: t('.started')
    end

    def backfill
      since = Date.iso8601(params[:since].to_s).beginning_of_day
      BackfillProviderJob.perform_later(@connection.provider, since.iso8601)

      redirect_to settings_provider_connections_path, notice: t('.started')
    rescue Date::Error
      redirect_to settings_provider_connections_path, alert: t('.missing_date')
    end

    private

    def set_connection
      return head :not_found unless ProviderConnection::PROVIDERS.include?(params[:provider])

      @connection = ProviderConnection.for(params[:provider])
    end

    def require_syncable_connection
      return if @connection.enabled? && Providers.poller_for(@connection)

      redirect_to settings_provider_connections_path,
                  alert: t('settings.provider_connections.not_enabled', provider: provider_name)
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

    def stored_records
      {
        'github' => { noun: 'pull request', count: PullRequest.count, since: PullRequest.minimum(:opened_at) },
        'heroku' => stored_deploys('heroku'),
        'deploys' => stored_deploys('deploys'),
        'qlty' => { noun: 'analysis report', count: CodeAnalysisRun.tracked.count,
                    since: CodeAnalysisRun.tracked.minimum(:analyzed_at) }
      }
    end

    def stored_deploys(source)
      deploys = Deployment.where(source:)
      { noun: 'deploy', count: deploys.count, since: deploys.minimum(:deployed_at) }
    end

    def provider_name
      t("providers.#{@connection.provider}")
    end

    def merged_settings
      @connection.settings.merge(connection_params.fetch(:settings, {}).to_h)
    end

    def excluded_logins_changed?
      before, after = @connection.saved_change_to_settings
      before.to_h['excluded_logins'] != after.to_h['excluded_logins']
    end

    def replay_notice(scope)
      scope == 'all' ? "Reprocessing all #{provider_name} events." : "Replaying unprocessed #{provider_name} events."
    end

    def render_unsaved
      @connection.restore_attributes(%i[credentials])
      render :edit, status: :unprocessable_content
    end

    def render_test_result(outcome, error = nil)
      render partial: 'test_result', locals: { provider: @connection.provider, outcome:, error: }
    end
  end
end
