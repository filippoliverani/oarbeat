# frozen_string_literal: true

module Providers
  def self.http = Rails.application.config.x.http || Providers::Http

  def self.normalizer_for(provider)
    case provider
    when 'github' then Providers::Github::Normalizer
    when 'heroku' then Providers::Heroku::Normalizer
    when 'datadog' then Providers::Datadog::Normalizer
    when 'jira' then Providers::Jira::Normalizer
    when 'qlty' then Providers::Qlty::Normalizer
    when 'deploys' then Providers::Deploys::Normalizer
    end
  end

  def self.poller_for(connection)
    return Rails.application.config.x.poller_for.call(connection) if Rails.application.config.x.poller_for

    case connection.provider
    when 'github' then Providers::Github::Poller.new(connection)
    when 'heroku' then Providers::Heroku::Poller.new(connection)
    when 'datadog' then Providers::Datadog::Poller.new(connection)
    when 'jira' then Providers::Jira::Poller.new(connection)
    end
  end

  def self.client_for(connection)
    case connection.provider
    when 'github' then Providers::Github::Client.new(connection)
    when 'heroku' then Providers::Heroku::Client.new(connection)
    when 'datadog' then Providers::Datadog::Client.new(connection)
    when 'jira' then Providers::Jira::Client.new(connection)
    end
  end
end
