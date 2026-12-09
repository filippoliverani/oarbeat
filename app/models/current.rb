# frozen_string_literal: true

class Current < ActiveSupport::CurrentAttributes
  attribute :excluded_logins, :session
  delegate :user, to: :session, allow_nil: true
end
