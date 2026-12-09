# frozen_string_literal: true

class Commit < ApplicationRecord
  include Attributable

  belongs_to :pull_request, optional: true
  belongs_to :deployment, optional: true
end
