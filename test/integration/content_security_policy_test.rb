# frozen_string_literal: true

require 'test_helper'

class ContentSecurityPolicyTest < ActionDispatch::IntegrationTest
  test 'pages refuse scripts without the request nonce and refuse to be framed' do
    get new_session_path

    policy = response.headers['Content-Security-Policy']

    assert_includes policy, "frame-ancestors 'none'"
    assert_includes policy, "form-action 'self' https://github.com"
    assert_match(/script-src 'self' 'nonce-[^']+'/, policy)
  end

  test 'pages send no report-only policy' do
    get new_session_path

    assert_nil response.headers['Content-Security-Policy-Report-Only']
  end

  test 'every script on a page with a chart carries the nonce the policy allows' do
    travel_to Time.utc(2026, 12, 9, 12)
    sign_in_as(users(:alice))
    %w[github heroku].each { ProviderConnection.create!(provider: it, enabled: true, last_synced_at: 5.minutes.ago) }
    (1..5).each do |number| # a tile draws its chart only from five deploys up
      Deployment.create!(external_id: "rel-#{number}", deployed_at: Time.utc(2026, 12, number, 12), status: 'succeeded')
    end

    get delivery_path(range: '30d')

    nonce = response.headers['Content-Security-Policy'][/'nonce-([^']+)'/, 1]
    scripts = css_select('script')

    assert_operator scripts.count { it.text.include?('Chartkick') }, :>=, 1
    assert_equal [nonce], scripts.pluck('nonce').uniq
  end
end
