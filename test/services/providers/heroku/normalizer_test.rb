# frozen_string_literal: true

require 'test_helper'

module Providers
  module Heroku
    class NormalizerTest < ActiveSupport::TestCase
      test 'a Deploy release becomes one deployment, once on replay' do
        expected = {
          'external_id' => '9f1c2d3e-4a5b-4c6d-8e7f-0a1b2c3d4e51', 'version' => 87, 'status' => 'pending',
          'description' => 'Deploy e5bd3914', 'is_rollback' => false, 'environment' => 'production',
          'deployed_at' => Time.utc(2026, 12, 3, 17)
        }

        2.times { normalize 'release:create', fixture('release_create') }

        assert_equal expected, Deployment.sole.attributes.slice(*expected.keys)
      end

      test 'a Promote release becomes one deployment that is not a rollback' do
        normalize 'release:create', fixture('release_promote')

        assert_equal [88, false], Deployment.sole.values_at(:version, :is_rollback)
      end

      test 'a Rollback release is flagged is_rollback' do
        normalize 'release:create', fixture('release_rollback')

        assert_predicate Deployment.sole, :is_rollback?
      end

      test 'a config-var release creates no deployment' do
        normalize 'release:create', fixture('release_config_change')

        assert_equal 0, Deployment.count
      end

      test 'a polled release fills commit_sha on a deployment the webhook created without one, ' \
           'and a later webhook update does not blank it' do
        normalize 'release:create', fixture('release_create')
        normalize 'release:polled', fixture('release_polled')

        normalize 'release:update', fixture('release_update_succeeded')

        assert_equal %w[e5bd3914e2e596debea16f433f57875b5b90bcd6 succeeded],
                     Deployment.sole.values_at(:commit_sha, :status)
      end

      test 'a deployment recorded after the alert of its incident gets the incident linked' do
        travel_to Time.utc(2026, 12, 3, 18)
        incident = Incident.create!(external_id: 'mon-1:a', triggered_at: Time.utc(2026, 12, 3, 17, 30))

        normalize 'release:update', fixture('release_update_succeeded')

        assert_equal Deployment.sole, incident.reload.deployment
      end

      private

      def normalize(event_type, payload)
        Normalizer.new.call(ProviderEvent.new(provider: 'heroku', event_type:, payload:))
      end

      def fixture(name)
        JSON.parse(file_fixture("providers/heroku/#{name}.json").read)
      end
    end
  end
end
