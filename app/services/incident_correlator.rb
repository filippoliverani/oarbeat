# frozen_string_literal: true

class IncidentCorrelator
  DEFAULT_WINDOW_MINUTES = 120

  def self.call(window: default_window, since: 7.days.ago)
    new(window:, since:).call
  end

  def self.default_window
    ProviderConnection.for('datadog').setting('correlation_window_minutes', DEFAULT_WINDOW_MINUTES).to_i.minutes
  end

  def initialize(window:, since:)
    @window = window
    @since = since
  end

  def call
    recent_incidents.count { it.link_to(latest_deployment_before(it.triggered_at)) }
  end

  private

  attr_reader :since, :window

  def recent_incidents
    Incident.where(triggered_at: since..)
  end

  def latest_deployment_before(time)
    Deployment.production_succeeded.where(deployed_at: (time - window)..time).order(deployed_at: :desc).first
  end
end
