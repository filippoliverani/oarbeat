# frozen_string_literal: true

class Current < ActiveSupport::CurrentAttributes
  attribute :excluded_logins, :session, :tracked_repositories
  delegate :user, to: :session, allow_nil: true
end
