# frozen_string_literal: true

require 'test_helper'

class IncidentCorrelatorTest < ActiveSupport::TestCase
  test 'links an incident to the latest production deployment inside the window' do
    deploy('rel-1', at: Time.utc(2026, 12, 3, 9))
    latest = deploy('rel-2', at: Time.utc(2026, 12, 3, 10))
    deploy('rel-staging', at: Time.utc(2026, 12, 3, 10, 30), environment: 'staging')
    incident = trigger('mon-1:cycle-1', at: Time.utc(2026, 12, 3, 11))

    linked = correlate

    assert_equal [1, latest.id], [linked, incident.reload.deployment_id]
  end

  test 'leaves an incident unlinked when the last deployment is older than the window' do
    deploy('rel-1', at: Time.utc(2026, 12, 3, 8, 59))
    incident = trigger('mon-1:cycle-1', at: Time.utc(2026, 12, 3, 11))

    linked = correlate

    assert_equal [0, nil], [linked, incident.reload.deployment_id]
  end

  test 'links an incident that arrived before its deployment was recorded' do
    incident = trigger('mon-1:cycle-1', at: Time.utc(2026, 12, 3, 11))
    correlate
    deployment = deploy('rel-1', at: Time.utc(2026, 12, 3, 10, 45))

    correlate

    assert_equal deployment.id, incident.reload.deployment_id
  end

  test 'moves an incident to a deployment recorded later between its linked deployment and its trigger' do
    deploy('rel-1', at: Time.utc(2026, 12, 3, 9))
    incident = trigger('mon-1:cycle-1', at: Time.utc(2026, 12, 3, 10, 5))
    correlate
    later = deploy('rel-2', at: Time.utc(2026, 12, 3, 10))

    correlate

    assert_equal later.id, incident.reload.deployment_id
  end

  private

  def correlate
    IncidentCorrelator.call(window: 120.minutes, since: Time.utc(2026, 12, 1))
  end

  def deploy(external_id, at:, environment: 'production')
    Deployment.create!(external_id:, deployed_at: at, status: 'succeeded', environment:)
  end

  def trigger(external_id, at:)
    Incident.create!(external_id:, monitor_id: external_id.split(':').first, status: 'triggered', triggered_at: at)
  end
end
