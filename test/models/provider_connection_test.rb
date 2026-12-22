# frozen_string_literal: true

require 'test_helper'

class ProviderConnectionTest < ActiveSupport::TestCase
  test 'stored credentials are not readable in the raw column' do
    connection = ProviderConnection.create!(provider: 'github', credentials: { 'api_token' => 'ghp_secret_token' })

    raw = ProviderConnection.connection.select_value(
      ProviderConnection.where(id: connection.id).select(:credentials).to_sql
    )

    assert_not_includes raw, 'ghp_secret_token'
  end

  test 'a blank credential field keeps the stored value' do
    connection = ProviderConnection.create!(provider: 'github', credentials: { 'api_token' => 'ghp_secret_token' })

    connection.assign_credentials('api_token' => '', 'webhook_secret' => 'whsec_new_shared')
    connection.save!

    assert_equal({ 'api_token' => 'ghp_secret_token', 'webhook_secret' => 'whsec_new_shared' },
                 connection.reload.credentials)
  end

  test 'writing the default Datadog site into an empty field keeps the saved keys' do
    connection = ProviderConnection.create!(provider: 'datadog', credentials: { 'api_key' => 'dd0123456789abcd' })

    connection.settings = { 'site' => 'datadoghq.com' }
    connection.assign_credentials({})

    assert_equal({ 'api_key' => 'dd0123456789abcd' }, connection.credentials)
  end

  test 'writing the same Jira host with a trailing slash or other case keeps the saved token' do
    connection = ProviderConnection.create!(provider: 'jira', settings: { 'site_url' => 'https://acme.atlassian.net' },
                                            credentials: { 'api_token' => 'jira-old-token-a1b2' })

    connection.settings = { 'site_url' => 'https://Acme.atlassian.net/' }
    connection.assign_credentials({})

    assert_equal({ 'api_token' => 'jira-old-token-a1b2' }, connection.credentials)
  end

  test 'a setting saved blank reads as its default' do
    connection = ProviderConnection.new(provider: 'heroku', settings: { 'environment' => '' })

    assert_equal 'production', connection.setting('environment', 'production')
    assert_nil connection.setting('environment')
  end

  test 'a connection with a recorded sync error reads as failed even when it synced recently' do
    connection = ProviderConnection.create!(
      provider: 'github', enabled: true, last_synced_at: 5.minutes.ago, last_sync_error: 'Bad credentials'
    )

    assert_equal :failed, connection.sync_state
  end

  test 'a push-only connection stays fresh for a week after its last report, ' \
       'and is stale before the first and after that week' do
    qlty = ProviderConnection.create!(provider: 'qlty', enabled: true)
    github = ProviderConnection.create!(provider: 'github', enabled: true, last_synced_at: 3.days.ago)

    before_first_report = qlty.sync_state
    qlty.update!(last_synced_at: 3.days.ago)
    within_the_week = qlty.sync_state
    qlty.update!(last_synced_at: 8.days.ago)
    after_the_week = qlty.sync_state

    assert_equal %i[stale fresh stale], [before_first_report, within_the_week, after_the_week]
    assert_equal :stale, github.sync_state
  end

  test 'only a provider-issued key long enough to hide behind four characters has an ending' do
    connection = ProviderConnection.new(
      provider: 'datadog', credentials: { 'api_key' => 'dd0123456789abcd', 'app_key' => 'short-key',
                                          'webhook_token' => 'chosen-by-the-team' }
    )

    assert_equal(['abcd', nil, nil], %w[api_key app_key webhook_token].map { connection.credential_ending(it) })
  end

  test 'the stale threshold defaults to 5 days and never goes below 1' do
    connection = ProviderConnection.create!(provider: 'jira')
    default = ProviderConnection.stale_after

    connection.update!(settings: { 'stale_after_days' => '0' })

    assert_equal [5.days, 1.day], [default, ProviderConnection.stale_after]
  end

  test 'a deploy that names no repository belongs to the only tracked one' do
    track 'acme/shop'

    assert_equal 'acme/shop', ProviderConnection.resolve_repository(nil)
  end

  test 'a deploy that names no repository is refused when several are tracked' do
    track 'acme/shop, acme/api'

    assert_raises(ProviderConnection::UnknownRepository) { ProviderConnection.resolve_repository(nil) }
  end

  test 'a repository is matched in any letter case and returned as configured' do
    track 'Acme/Shop'

    assert_equal 'Acme/Shop', ProviderConnection.resolve_repository('acme/shop')
  end

  private

  def track(repositories)
    ProviderConnection.create!(provider: 'github', settings: { 'repo' => repositories })
  end
end
