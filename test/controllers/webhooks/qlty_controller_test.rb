# frozen_string_literal: true

require 'test_helper'

module Webhooks
  class QltyControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test class for the Qlty webhook
    TOKEN = 'qlty-shared-token'
    SHA = '4f0c2a9d1e7b3a5c6d8e9f00112233445566778a'
    LISTED_SMELLS = [
      { 'path' => 'app/models/user.rb', 'start_line' => 12, 'end_line' => 12, 'rule' => 'function-parameters',
        'category' => 'structure', 'debt_minutes' => 17,
        'message' => 'Function with many parameters (count = 7): register' },
      { 'path' => 'app/services/checkout.rb', 'start_line' => 40, 'end_line' => 71, 'rule' => 'similar-code',
        'category' => 'duplication', 'debt_minutes' => 2000,
        'message' => 'Found 32 lines of similar code in 2 locations (mass = 68)' },
      { 'path' => 'app/services/checkout.rb', 'start_line' => 8, 'end_line' => 38, 'rule' => 'function-complexity',
        'category' => 'structure', 'debt_minutes' => 50,
        'message' => 'Function with high complexity (count = 42): call' },
      { 'path' => 'app/services/checkout.rb', 'start_line' => 20, 'end_line' => 30, 'rule' => 'nested-control-flow',
        'category' => 'structure', 'debt_minutes' => 25, 'message' => 'Deeply nested control flow (level = 5)' },
      { 'path' => 'config/routes.rb', 'start_line' => 1, 'end_line' => 80, 'rule' => 'file-complexity',
        'category' => 'structure', 'debt_minutes' => 15, 'message' => 'High total complexity (count = 61)' }
    ].freeze

    test 'a report with the webhook token is accepted and stored under its repository and commit' do
      connect_qlty

      deliver report_body, token: TOKEN

      assert_response :accepted
      assert_equal ['report', "acme/shop@#{SHA}", Time.utc(2026, 12, 11, 10, 25)],
                   ProviderEvent.sole.values_at(:event_type, :external_id, :occurred_at)
    end

    test 'a report with a wrong or missing token is rejected with 401' do
      connect_qlty

      deliver report_body, token: 'not-the-token'
      wrong_token_status = response.status
      deliver report_body, token: nil

      assert_equal [401, 401], [wrong_token_status, response.status]
      assert_equal 0, ProviderEvent.count
    end

    test 'a report without a repository or a commit, or with an analysis time that is not a time, ' \
         'is rejected with 400' do
      connect_qlty

      deliver report_body('repository' => nil), token: TOKEN
      no_repository_status = response.status
      deliver report_body('commit_sha' => ''), token: TOKEN
      no_commit_status = response.status
      deliver report_body('analyzed_at' => 'yesterday'), token: TOKEN

      assert_equal [400, 400, 400], [no_repository_status, no_commit_status, response.status]
      assert_equal 0, ProviderEvent.count
    end

    test 'a report whose analysis time is a number is rejected with 400' do
      connect_qlty

      deliver report_body('analyzed_at' => 1_765_448_700), token: TOKEN

      assert_response :bad_request
      assert_equal 0, ProviderEvent.count
    end

    test "a form with Qlty's metrics and smells files is stored as a version 1 report that lists each smell " \
         'with its message and without its snippet' do # rubocop:disable Minitest/MultipleAssertions -- the status, the stored event with its list, the run and the files
      connect_qlty
      ProviderConnection.create!(provider: 'github', enabled: true, settings: { 'repo' => 'acme/shop' })

      perform_enqueued_jobs { deliver_form }

      assert_response :accepted
      assert_equal ['report', "acme/shop@#{SHA}", Time.utc(2026, 12, 11, 10, 25)],
                   ProviderEvent.sole.values_at(:event_type, :external_id, :occurred_at)
      assert_equal LISTED_SMELLS, ProviderEvent.sole.payload['smells']
      assert_equal ['acme/shop', 4, 5, 1, 2107, 180, 875],
                   CodeAnalysisRun.sole.values_at(:repository, :files_count, :smells_count, :duplication_smells_count,
                                                  :debt_minutes, :complexity, :lines)
      assert_equal [['app/javascript/cart.js', 9, 0, 0, 75], ['app/models/user.rb', 22, 1, 17, 180],
                    ['app/services/checkout.rb', 149, 3, 2075, 620], ['config/routes.rb', nil, 1, 15, nil]],
                   AnalyzedFile.order(:path).pluck(:path, :complexity, :smells, :debt_minutes, :lines)
    end

    test "a form missing a file or a field, or whose files are not Qlty's JSON, is rejected with 400" do
      connect_qlty
      no_line_range = '[{"ruleKey":"similar-code","category":"CATEGORY_DUPLICATION","effortMinutes":5,' \
                      '"message":"Found similar code","location":{"path":"a.rb"}}]'

      deliver_form smells: nil
      no_smells_status = response.status
      deliver_form metrics: 'not json'
      not_json_status = response.status
      deliver_form metrics: '{}'
      no_stats_status = response.status
      deliver_form analyzed_at: nil
      no_time_status = response.status
      deliver_form smells: no_line_range

      assert_equal [400, 400, 400, 400, 400],
                   [no_smells_status, not_json_status, no_stats_status, no_time_status, response.status]
      assert_equal 0, ProviderEvent.count
    end

    test 'a JSON report that carries a list of smells is stored without the list' do
      connect_qlty
      smell = { 'path' => 'app/models/user.rb', 'start_line' => 1, 'end_line' => 2, 'rule' => 'made-up',
                'category' => 'structure', 'debt_minutes' => 1, 'message' => 'Not from Qlty' }

      deliver report_body('smells' => [smell]), token: TOKEN

      assert_response :accepted
      assert_equal %w[analyzed_at branch commit_sha duplication_smells files repository version],
                   ProviderEvent.sole.payload.keys.sort
    end

    private

    def connect_qlty
      ProviderConnection.create!(provider: 'qlty', enabled: true, credentials: { 'webhook_token' => TOKEN })
    end

    def report_body(changes = {})
      JSON.parse(file_fixture('providers/qlty/report.json').read).merge(changes).to_json
    end

    def deliver(body, token:)
      headers = { 'Content-Type' => 'application/json', 'X-Oarbeat-Token' => token }.compact

      post webhooks_qlty_path, params: body, headers:
    end

    def deliver_form(changes = {})
      fields = { repository: 'acme/shop', commit_sha: SHA, branch: 'main', analyzed_at: '2026-12-11T11:25:00+01:00',
                 metrics: fixture_file_upload('providers/qlty/metrics.json', 'application/json'),
                 smells: fixture_file_upload('providers/qlty/smells.json', 'application/json') }

      post webhooks_qlty_path, params: fields.merge(changes).compact, headers: { 'X-Oarbeat-Token' => TOKEN }
    end
  end
end
