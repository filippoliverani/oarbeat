# frozen_string_literal: true

ENV['RAILS_ENV'] ||= 'test'

require 'simplecov'
require 'undercover/simplecov_formatter'

SimpleCov.formatter = SimpleCov::Formatter::Undercover
SimpleCov.start do
  add_filter(%r{^/test/})
  enable_coverage(:branch)
end

require_relative '../config/environment'
require 'rails/test_help'
require_relative 'support/fake_http'
require_relative 'support/fake_poller'
require_relative 'test_helpers/session_test_helper'

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)
    parallelize_setup { |worker| SimpleCov.command_name("#{SimpleCov.command_name}-#{worker}") }
    parallelize_teardown { SimpleCov.result }

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...
    teardown do
      Rails.application.config.x.http = nil
      Rails.application.config.x.poller_for = nil
    end

    def fake_http
      @fake_http ||= Rails.application.config.x.http = FakeHttp.new
    end
  end
end

module ActionDispatch
  class IntegrationTest
    def sign_in_as_steward(user = users(:alice), admin: false)
      user.update!(steward: true, admin:)
      sign_in_as(user)
    end

    def sign_in_as_admin(user = users(:alice))
      user.update!(admin: true)
      sign_in_as(user)
    end
  end
end
