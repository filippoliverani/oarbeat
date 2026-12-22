# frozen_string_literal: true

require 'test_helper'

module Providers
  module Deploys
    class NormalizerTest < ActiveSupport::TestCase
      SHA = '4f0c2a9d1e7b3a5c6d8e9f00112233445566778a'

      setup do
        ProviderConnection.create!(provider: 'github', enabled: true, settings: { 'repo' => 'acme/shop, acme/api' })
      end

      test 'a succeeded production deploy is stored with its service, repository and commit' do
        connect_deploys

        normalize deploy('commit_sha' => SHA.upcase)

        assert_equal ['deploys', 'api', 'acme/api', SHA, 'succeeded', 'production', Time.utc(2026, 12, 11, 10, 25)],
                     Deployment.sole.values_at(:source, :service, :repository, :commit_sha, :status, :environment,
                                               :deployed_at)
      end

      test 'a deploy to another environment is ignored' do
        connect_deploys

        assert_equal :ignored, normalize(deploy('environment' => 'staging'))
        assert_equal 0, Deployment.count
      end

      test 'a deploy to the configured production environment name is stored' do
        connect_deploys 'production_environment' => 'prod'

        normalize deploy('environment' => 'PROD')

        assert_equal 'production', Deployment.sole.environment
      end

      test 'two services reusing a deploy id are stored as two deploys' do
        connect_deploys

        normalize deploy('id' => '42', 'service' => 'api')
        normalize deploy('id' => '42', 'service' => 'web')

        assert_equal %w[api web], Deployment.order(:service).pluck(:service)
      end

      test 'a malformed commit sha fails the event and keeps it stored' do
        connect_deploys
        event = ProviderEvent.create!(provider: 'deploys', event_type: 'deploy', external_id: 'api:run-42:succeeded',
                                      payload: deploy('commit_sha' => 'main'), occurred_at: Time.current)

        assert_raises(ArgumentError) { ProcessProviderEventJob.perform_now(event) }

        assert_nil event.reload.processed_at
      end

      test 'a deploy with an unknown status fails and stores no deploy' do
        connect_deploys

        assert_raises(ArgumentError) { normalize deploy('status' => 'success') }

        assert_equal 0, Deployment.count
      end

      test 'a deploy in a payload version Oarbeat does not know fails and stores no deploy' do
        connect_deploys

        assert_raises(Normalizer::UnsupportedVersion) { normalize deploy('version' => 2) }

        assert_equal 0, Deployment.count
      end

      test 'a deploy that names no repository fails while several are tracked' do
        connect_deploys

        assert_raises(ProviderConnection::UnknownRepository) { normalize deploy('repository' => nil) }
      end

      private

      def connect_deploys(settings = {})
        ProviderConnection.create!(provider: 'deploys', enabled: true, settings:)
      end

      def deploy(changes = {})
        {
          'version' => 1, 'id' => 'run-42', 'repository' => 'acme/api', 'service' => 'api', 'commit_sha' => SHA,
          'status' => 'succeeded', 'deployed_at' => '2026-12-11T10:25:00Z'
        }.merge(changes)
      end

      def normalize(payload)
        Normalizer.new.call(ProviderEvent.new(event_type: 'deploy', payload:))
      end
    end
  end
end
