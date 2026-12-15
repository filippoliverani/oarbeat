# frozen_string_literal: true

require 'test_helper'

module Home
  class ReadingsControllerTest < ActionDispatch::IntegrationTest
    FRAME = { 'Turbo-Frame' => 'home_readings' }.freeze

    setup do
      travel_to Time.utc(2026, 12, 9, 12)
      %w[github heroku].each { ProviderConnection.create!(provider: it, enabled: true, last_synced_at: 5.minutes.ago) }
      (1..5).each { |day| deploy("rel-#{day}", Time.utc(2026, 12, day, 12)) }
    end

    test "the readings show the team's deploys for the range" do # rubocop:disable Minitest/MultipleAssertions -- the frame, the figure, its evidence link and the beat strip
      sign_in_as users(:alice)

      get home_readings_path(range: '30d'), headers: FRAME

      assert_select 'turbo-frame#home_readings[target="_top"]'
      assert_select '#tile-deploys p.figure', '5'
      assert_select '#tile-deploys a[href=?]', '/deploys?range=30d', 'See 5 deploys'
      assert_select 'section[aria-labelledby="beat-strip-title"] svg[aria-label^="5 production deploys"]'
    end

    test 'a signed-out request for the readings reloads the whole page as the home page' do # rubocop:disable Minitest/MultipleAssertions -- the redirect, no readings, and the reload meta
      get home_readings_path, headers: FRAME

      assert_redirected_to root_path
      follow_redirect!(headers: FRAME.dup)

      assert_select '[id^="tile-"]', count: 0
      assert_select 'turbo-frame#home_readings', count: 0
      assert_select 'meta[name="turbo-visit-control"][content="reload"]'
    end

    test 'the readings show no charts and follow the range' do
      deploy('rel-oct', Time.utc(2026, 10, 1, 12))
      sign_in_as users(:alice)

      get home_readings_path(range: '90d'), headers: FRAME

      assert_select '#tile-deploys p.figure', '6'
      assert_empty(css_select('script').select { it.text.include?('Chartkick') })
      assert_select 'h2', text: 'Rework rate', count: 0
    end

    test 'the time to restore reading leaves out the table of resolved incidents' do
      ProviderConnection.create!(provider: 'datadog', enabled: true, last_synced_at: 5.minutes.ago)
      Incident.create!(external_id: 'mon-1:a', triggered_at: Time.utc(2026, 12, 3), resolved_at: Time.utc(2026, 12, 4))
      sign_in_as users(:alice)

      get home_readings_path(range: '30d'), headers: FRAME

      assert_select '#tile-time-to-restore p.figure', '24 h'
      assert_select '#tile-time-to-restore', text: /Resolved incidents/, count: 0
    end

    test 'an empty reading links to the home page for the last 90 days' do
      sign_in_as users(:alice)

      get home_readings_path(range: '30d'), headers: FRAME

      assert_select '#tile-lead-time a[href=?]', '/?range=90d', 'See the last 90 days'
    end

    test 'opening the readings as a page goes to the home page for the same range' do
      sign_in_as users(:alice)

      get home_readings_path(range: '90d')

      assert_redirected_to root_path(range: '90d')
    end

    private

    def deploy(external_id, deployed_at)
      Deployment.create!(external_id:, deployed_at:, status: 'succeeded')
    end
  end
end
