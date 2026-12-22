# frozen_string_literal: true

require 'test_helper'

class DockerfileTest < ActiveSupport::TestCase
  test 'the Docker image has the Ruby version the Gemfile requires' do
    image_version = Rails.root.join('Dockerfile').read[/^FROM \S*ruby:([\d.]+)/, 1]

    assert_equal Rails.root.join('.ruby-version').read.strip.delete_prefix('ruby-'), image_version
  end
end
