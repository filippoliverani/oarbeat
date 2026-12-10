# frozen_string_literal: true

class PullRequestFile < ApplicationRecord
  GENERATED_PATH = '(^|/)(vendor/|[^/]+\.lock$|package-lock\.json$|pnpm-lock\.yaml$|db/schema\.rb$|db/structure\.sql$)'

  belongs_to :pull_request

  scope :excluding_generated, -> { where.not('pull_request_files.path ~ ?', GENERATED_PATH) }
end
