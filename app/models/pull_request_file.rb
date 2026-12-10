# frozen_string_literal: true

class PullRequestFile < ApplicationRecord
  belongs_to :pull_request
end
