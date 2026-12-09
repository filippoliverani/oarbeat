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

    connection.assign_credentials('api_token' => '', 'webhook_secret' => 'whsec_new')
    connection.save!

    assert_equal({ 'api_token' => 'ghp_secret_token', 'webhook_secret' => 'whsec_new' }, connection.reload.credentials)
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

  test 'only a provider-issued key long enough to hide behind four characters has an ending' do
    connection = ProviderConnection.new(
      provider: 'datadog', credentials: { 'api_key' => 'dd0123456789abcd', 'app_key' => 'short-key',
                                          'webhook_token' => 'chosen-by-the-team' }
    )

    assert_equal(['abcd', nil, nil], %w[api_key app_key webhook_token].map { connection.credential_ending(it) })
  end
end
