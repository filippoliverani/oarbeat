# frozen_string_literal: true

require 'test_helper'

module Providers
  class HttpTest < ActiveSupport::TestCase
    test 'get wraps an invalid URL in Http::Error' do
      error = assert_raises(Providers::Http::Error) { Providers::Http.get('https://api.github.com/repos/acme shop') }

      assert_match(/URI::InvalidURIError/, error.message)
    end
  end
end
