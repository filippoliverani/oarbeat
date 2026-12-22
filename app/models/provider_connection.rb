# frozen_string_literal: true

class ProviderConnection < ApplicationRecord
  PROVIDERS = %w[github heroku datadog jira qlty].freeze
  PUSH_STALE_AFTER = 7.days

  CREDENTIAL_KEYS = {
    'github' => %w[api_token webhook_secret],
    'heroku' => %w[api_token webhook_secret],
    'datadog' => %w[api_key app_key webhook_token],
    'jira' => %w[email api_token webhook_secret],
    'qlty' => %w[webhook_token]
  }.freeze

  SETTING_KEYS = {
    'github' => %w[repo pr_size_loc_threshold excluded_logins],
    'heroku' => %w[app_name environment],
    'datadog' => %w[site prod_tags correlation_window_minutes],
    'jira' => %w[site_url project_key in_progress_statuses stale_after_days],
    'qlty' => %w[branch]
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

  def self.tracked_repository
    self.for('github').setting('repo')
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
    setting(key).to_s.split(',').map(&:strip).compact_blank.presence || default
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
