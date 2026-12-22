# frozen_string_literal: true

module Contributor
  def self.excluded_logins
    Current.excluded_logins ||= ProviderConnection.for('github').setting_list('excluded_logins').map(&:downcase)
  end

  def self.excluded?(login)
    login.blank? || login.end_with?('[bot]') || excluded_logins.include?(login.downcase)
  end
end
