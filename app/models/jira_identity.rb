# frozen_string_literal: true

class JiraIdentity < ApplicationRecord
  normalizes :github_login, with: ->(login) { login.strip.presence }

  scope :mapped_to, ->(login) { where(github_login: login) }
end
