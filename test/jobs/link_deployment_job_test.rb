# frozen_string_literal: true

require 'test_helper'

class LinkDeploymentJobTest < ActiveJob::TestCase
  COMPARE = 'https://api.github.com/repos/acme/shop/compare'

  setup { fake_http }

  test 'a stored deploy is linked to the commits since the previous deploy of its service' do
    connect_github
    fake_http.stub_get("#{COMPARE}/aaa...bbb", body: { 'commits' => [{ 'sha' => 'aab' }, { 'sha' => 'bbb' }] })

    second = perform_enqueued_jobs do
      deploy('aaa', hour: 10)
      deploy('bbb', hour: 11)
    end

    assert_equal %w[aab bbb], Commit.where(deployment: second).pluck(:sha).sort
  end

  test 'a deploy delivered by webhook is linked without a poll' do
    connect_github
    ProviderConnection.create!(provider: 'heroku', enabled: true, settings: { 'app_name' => 'acme-shop-production' })
    payload = JSON.parse(file_fixture('providers/heroku/release_polled.json').read)

    perform_enqueued_jobs do
      ProviderEvent.ingest(provider: 'heroku', event_type: 'release:polled', external_id: 'delivery-1', payload:)
    end

    assert_equal %w[e5bd3914e2e596debea16f433f57875b5b90bcd6], Deployment.sole.commits.pluck(:sha)
  end

  test 'a deploy stored after a later one takes back its own commits' do
    connect_github
    fake_http.stub_get("#{COMPARE}/aaa...ccc", body: { 'commits' => [{ 'sha' => 'bbb' }, { 'sha' => 'ccc' }] })
    fake_http.stub_get("#{COMPARE}/aaa...bbb", body: { 'commits' => [{ 'sha' => 'bbb' }] })

    later, earlier = perform_enqueued_jobs do
      deploy('aaa', hour: 10)
      [deploy('ccc', hour: 12), deploy('bbb', hour: 11)]
    end

    assert_equal({ 'bbb' => earlier.id, 'ccc' => later.id },
                 Commit.where(sha: %w[bbb ccc]).pluck(:sha, :deployment_id).to_h)
  end

  test 'a deploy stored during a backfill of its source is left to the poll' do
    connect_github
    ProviderConnection.create!(provider: 'heroku', enabled: true, backfill_started_at: 1.minute.ago)

    perform_enqueued_jobs do
      deploy('aaa', hour: 10)
      deploy('bbb', hour: 11)
    end

    assert_empty fake_http.requests
    assert_equal 0, ProviderEvent.where(event_type: 'deployment_commits').count
  end

  test 'a deploy is not linked while GitHub is not connected' do
    perform_enqueued_jobs { deploy('aaa', hour: 10) }

    assert_equal 0, ProviderEvent.where(event_type: 'deployment_commits').count
  end

  test 'a rate-limited link is retried when the limit resets' do
    freeze_time
    connect_github
    fake_http.stub_error("#{COMPARE}/aaa...bbb",
                         Providers::RateLimited.new('limit', status: 429, body: '', reset_at: 10.minutes.from_now))
    deploy('aaa', hour: 10)
    second = deploy('bbb', hour: 11)
    clear_enqueued_jobs

    LinkDeploymentJob.perform_now(second)

    assert_enqueued_with job: LinkDeploymentJob, args: [second], at: 10.minutes.from_now
  end

  private

  def connect_github
    ProviderConnection.create!(provider: 'github', enabled: true, settings: { 'repo' => 'acme/shop' },
                               credentials: { 'api_token' => 't' })
  end

  def deploy(sha, hour:)
    Deployment.record!(source: 'heroku', id: "rel-#{sha}", service: 'api', status: 'succeeded', commit_sha: sha,
                       deployed_at: Time.utc(2026, 12, 3, hour), is_rollback: false)
  end
end
