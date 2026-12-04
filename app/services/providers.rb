# frozen_string_literal: true

module Providers
  def self.http = Rails.application.config.x.http || Providers::Http

  def self.normalizer_for(_provider) = nil

  def self.poller_for(connection) = Rails.application.config.x.poller_for&.call(connection)

  def self.client_for(connection)
    case connection.provider
    when 'github' then Providers::Github::Client.new(connection)
    end
  end
end
