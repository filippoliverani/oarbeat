# frozen_string_literal: true

require 'test_helper'

# The static error pages cannot load the app's stylesheet, so they repeat its token values.
class ErrorPagesTest < ActiveSupport::TestCase
  HEX = /#\h{6}\b/
  PAGES = %w[400 404 406-unsupported-browser 422 500].freeze

  test 'every color on the error pages is a token of the stylesheet' do
    tokens = Rails.root.join('app/assets/tailwind/application.css').read.scan(HEX).map(&:upcase)

    strays = PAGES.index_with { Rails.public_path.join("#{it}.html").read.scan(HEX).map(&:upcase).uniq - tokens }

    assert_equal PAGES.index_with { [] }, strays
  end
end
