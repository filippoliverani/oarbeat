# frozen_string_literal: true

class ProviderConnection < ApplicationRecord
  class UnknownRepository < StandardError; end

  PROVIDERS = %w[github heroku datadog jira qlty deploys].freeze
  DEPLOY_PROVIDERS = %w[heroku deploys github].freeze
  PUSH_STALE_AFTER = 7.days

  CREDENTIAL_KEYS = {
    'github' => %w[api_token webhook_secret],
    'heroku' => %w[api_token webhook_secret],
    'datadog' => %w[api_key app_key webhook_token],
    'jira' => %w[email api_token webhook_secret],
    'qlty' => %w[webhook_token],
    'deploys' => %w[webhook_secret]
  }.freeze

  SETTING_KEYS = {
    'github' => %w[repo deploy_environments pr_size_loc_threshold excluded_logins],
    'heroku' => %w[app_name],
    'datadog' => %w[site prod_tags correlation_window_minutes],
    'jira' => %w[site_url project_key in_progress_statuses stale_after_days],
    'qlty' => %w[branch],
    'deploys' => %w[production_environment]
  }.freeze

  PROVIDER_ISSUED_CREDENTIALS = %w[api_key api_token app_key].freeze
  SHORTEST_CREDENTIAL_WITH_ENDING = 12

  REQUIRED_SETTINGS = %w[repo app_name].freeze
  NUMERIC_SETTINGS = %w[pr_size_loc_threshold correlation_window_minutes stale_after_days].freeze

  serialize :credentials, coder: JSON, type: Hash
  encrypts :credentials

  validates :provider, inclusion: { in: PROVIDERS }, uniqueness: true
  validate :site_url_uses_https

  def self.for(provider)
    find_or_initialize_by(provider:)
  end

  def self.pr_size_threshold
    self.for('github').setting('pr_size_loc_threshold', 400).to_i
  end

  def self.stale_after
    [self.for('jira').setting('stale_after_days', 5).to_i, 1].max.days
  end

  def self.tracked_repositories
    Current.tracked_repositories ||= self.for('github').setting_list('repo').uniq(&:downcase)
  end

  def self.repository_named(name)
    tracked_repositories.find { it.casecmp?(name) } if name.is_a?(String)
  end

  def self.resolve_repository(name)
    if name.blank?
      raise UnknownRepository, 'the deploy names no repository and several are tracked' if tracked_repositories.many?

      return tracked_repositories.first
    end
    return name if tracked_repositories.empty?

    repository_named(name) || raise(UnknownRepository, "#{name} is not one of the tracked repositories")
  end

  def self.deploy_sources
    where(provider: DEPLOY_PROVIDERS, enabled: true).select(&:deploy_source?).map(&:provider)
                                                    .sort_by { DEPLOY_PROVIDERS.index(it) }
  end

  def self.deploys_connected?
    deploy_sources.any?
  end

  def credential(key)
    credentials[key]
  end

  def credential_ending(key)
    return unless PROVIDER_ISSUED_CREDENTIALS.include?(key)

    value = credential(key).to_s
    value.last(4) if value.length >= SHORTEST_CREDENTIAL_WITH_ENDING
  end

  def setting(key, default = nil)
    settings[key].presence || default
  end

  def setting_list(key, default = [])
    setting(key).to_s.split(',').map(&:strip).compact_blank.uniq.presence || default
  end

  def assign_credentials(hash)
    self.credentials = credentials.merge(hash.to_h.slice(*CREDENTIAL_KEYS.fetch(provider, [])).compact_blank)
  end

  def sync_state
    return :not_connected if new_record? || !enabled?
    return :failed if last_sync_error.present?
    return :stale if last_synced_at.nil? || last_synced_at < stale_after.ago

    :fresh
  end

  def backfilling?
    backfill_started_at.present?
  end

  def deploy_source?
    enabled? && (provider != 'github' || setting_list('deploy_environments').any?)
  end

  def push_only?
    Providers.client_for(self).nil?
  end

  private

  def stale_after
    push_only? ? PUSH_STALE_AFTER : 1.hour
  end

  def site_url_uses_https
    url = setting('site_url')
    return if url.nil? || url.match?(%r{\Ahttps://}i)

    errors.add(:site_url, 'The Jira site URL must start with https://')
  end
end
