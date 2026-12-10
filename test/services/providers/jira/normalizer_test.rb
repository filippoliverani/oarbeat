# frozen_string_literal: true

require 'test_helper'

module Providers
  module Jira
    class NormalizerTest < ActiveSupport::TestCase
      STARTED_AT = Time.utc(2026, 12, 3, 10)
      CREATED_AT = Time.utc(2026, 12, 3, 9)
      ALICE_ACCOUNT = '5b10a2844c20165700ede21g'

      setup do
        ProviderConnection.create!(provider: 'jira', enabled: true, settings: { 'project_key' => 'OAR' })
      end

      test 'a transition to In Progress sets started_at, once on replay' do
        normalize fixture('issue_created')
        normalize fixture('issue_updated_in_progress')

        normalize fixture('issue_updated_in_progress')

        assert_equal ['OAR-42', 'In Progress', 'Story', 'Show cycle time on Flow', STARTED_AT],
                     Issue.sole.values_at(:external_id, :status, :issue_type, :title, :started_at)
      end

      test 'a second transition to In Progress does not move started_at' do
        normalize fixture('issue_updated_in_progress')

        normalize fixture('issue_updated_in_progress').merge('timestamp' => 1_796_378_400_000)

        assert_equal STARTED_AT, Issue.sole.started_at
      end

      test 'a transition to an in-progress status set in another case still sets started_at' do
        ProviderConnection.for('jira').update!(settings: { 'project_key' => 'OAR',
                                                           'in_progress_statuses' => 'in progress' })

        normalize fixture('issue_updated_in_progress')

        assert_equal STARTED_AT, Issue.sole.started_at
      end

      test 'an issue created in In Progress takes its creation time as started_at' do
        created = fixture('issue_created')
        created['issue']['fields']['status'] = { 'name' => 'In Progress' }

        normalize created

        assert_equal Time.zone.at(created['timestamp'] / 1000), Issue.sole.started_at
      end

      test 'a polled issue created in In Progress with no status change takes its creation time as started_at' do
        polled = created_in_progress(fixture('issue_polled'))
        polled['issue']['fields']['status'] = { 'name' => 'In Progress' }
        polled['changelog'] = polled['changelog'].first(1)

        normalize polled, event_type: 'issue:polled'

        assert_equal CREATED_AT, Issue.sole.started_at
      end

      test 'a polled issue whose first status change leaves In Progress takes its creation time as started_at' do
        polled = created_in_progress(fixture('issue_polled'))
        polled['changelog'] = polled['changelog'].values_at(0, 2)

        normalize polled, event_type: 'issue:polled'

        assert_equal CREATED_AT, Issue.sole.started_at
      end

      test 'a resolved issue gets completed_at and a reopened one loses it' do
        normalize fixture('issue_updated_done')
        completed_at = Issue.sole.completed_at

        normalize reopened(fixture('issue_updated_done'))

        assert_equal [Time.utc(2026, 12, 4, 10), nil], [completed_at, Issue.sole.completed_at]
      end

      test 'a polled issue takes started_at from its changelog history' do
        normalize fixture('issue_polled'), event_type: 'issue:polled'

        assert_equal ['Done', STARTED_AT, Time.utc(2026, 12, 4, 10)],
                     Issue.sole.values_at(:status, :started_at, :completed_at)
      end

      test 'an issue from another project is ignored' do
        payload = fixture('issue_updated_in_progress')
        payload['issue']['key'] = 'ZZZ-42'

        result = normalize payload

        assert_equal [:ignored, 0, 0], [result, Issue.count, JiraIdentity.count]
      end

      test 'an issue event records its assignee\'s account id and one Jira identity, ' \
           'and a later event with a new display name renames that identity and keeps its GitHub login' do
        normalize fixture('issue_created')
        JiraIdentity.sole.update!(github_login: 'alice')
        renamed = fixture('issue_updated_in_progress')
        renamed['issue']['fields']['assignee']['displayName'] = 'Alice Renamed'

        normalize renamed

        assert_equal ['Alice Renamed', ALICE_ACCOUNT], Issue.sole.values_at(:assignee, :assignee_account_id)
        assert_equal [ALICE_ACCOUNT, 'Alice Renamed', 'alice'],
                     JiraIdentity.sole.values_at(:account_id, :display_name, :github_login)
      end

      test 'an issue whose assignee was removed stores no assignee' do
        normalize fixture('issue_updated_in_progress')
        unassigned = fixture('issue_updated_in_progress')
        unassigned['issue']['fields']['assignee'] = nil

        normalize unassigned

        assert_equal [nil, nil], Issue.sole.values_at(:assignee, :assignee_account_id)
      end

      private

      def normalize(payload, event_type: payload['webhookEvent'])
        Normalizer.new.call(ProviderEvent.new(provider: 'jira', event_type:, payload:))
      end

      def created_in_progress(payload)
        payload['issue']['fields']['created'] = CREATED_AT.iso8601
        payload
      end

      def reopened(payload)
        payload['issue']['fields'].merge!('resolutiondate' => nil, 'status' => { 'name' => 'In Progress' })
        payload.merge('timestamp' => 1_796_382_000_000)
      end

      def fixture(name)
        JSON.parse(file_fixture("providers/jira/#{name}.json").read)
      end
    end
  end
end
