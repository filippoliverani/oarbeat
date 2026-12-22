# frozen_string_literal: true

require 'test_helper'

class FetchReleaseCommitJobTest < ActiveJob::TestCase
  APP = 'https://api.heroku.com/apps/acme-shop-production'
  RELEASE = "#{APP}/releases/9f1c2d3e-4a5b-4c6d-8e7f-0a1b2c3d4e51".freeze
  SLUG = "#{APP}/slugs/7a8b9c0d-1e2f-4a3b-8c4d-5e6f7a8b9c01".freeze

  setup { fake_http }

  test 'a release delivered by webhook gets its commit without waiting for the poll' do
    connect_heroku
    fake_http.stub_get(RELEASE, body: webhook['data'])
    fake_http.stub_get(SLUG, body: { 'commit' => 'e5bd3914e2e596debea16f433f57875b5b90bcd6' })

    deliver

    assert_equal 'e5bd3914e2e596debea16f433f57875b5b90bcd6', Deployment.sole.commit_sha
  end

  test 'a release with no slug is asked for once' do
    connect_heroku
    fake_http.stub_get(RELEASE, body: webhook['data'].merge('slug' => nil))

    deliver

    assert_equal [RELEASE], fake_http.requests.map(&:first)
    assert_nil Deployment.sole.commit_sha
  end

  test 'a release stored during a backfill is left to the backfill' do
    connect_heroku backfill_started_at: 1.minute.ago

    deliver

    assert_empty fake_http.requests
    assert_nil Deployment.sole.commit_sha
  end

  private

  def connect_heroku(**)
    ProviderConnection.create!(provider: 'heroku', enabled: true,
                               settings: { 'app_name' => 'acme-shop-production' }, **)
  end

  def webhook
    JSON.parse(file_fixture('providers/heroku/release_update_succeeded.json').read)
  end

  def deliver
    perform_enqueued_jobs do
      ProviderEvent.ingest(provider: 'heroku', event_type: 'release:update', external_id: 'delivery-1',
                           payload: webhook)
    end
  end
end
