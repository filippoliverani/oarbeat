# frozen_string_literal: true

require 'test_helper'

class DeploymentTest < ActiveSupport::TestCase
  RANGE = Time.utc(2026, 12, 1)..Time.utc(2026, 12, 2)

  test 'a rollback on another service does not mark the previous deploy failed' do
    deploy('api', at: Time.utc(2026, 12, 1, 10))
    deploy('web', at: Time.utc(2026, 12, 1, 11), is_rollback: true)

    assert_empty Deployment.failed_ids(RANGE)
  end

  test 'a rollback on the same service marks the previous deploy failed' do
    failed = deploy('api', at: Time.utc(2026, 12, 1, 10))
    deploy('api', at: Time.utc(2026, 12, 1, 11), is_rollback: true)

    assert_equal [failed.id], Deployment.failed_ids(RANGE)
  end

  test 'a deploy from a source other than Heroku is stored under its source and id' do
    deployment = Deployment.record!(source: 'deploys', id: 'run-42', service: 'api', status: 'succeeded',
                                    commit_sha: 'a' * 40, deployed_at: Time.utc(2026, 12, 1), is_rollback: false)

    assert_equal ['deploys:run-42', 'deploys'], deployment.values_at(:external_id, :source)
  end

  private

  def deploy(service, at:, is_rollback: false)
    Deployment.create!(external_id: "#{service}-#{at.hour}", repository: 'acme/shop', service:, deployed_at: at,
                       is_rollback:, status: 'succeeded')
  end
end
