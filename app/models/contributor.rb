# frozen_string_literal: true

module Contributor
  def self.excluded_logins
    Current.excluded_logins ||= ProviderConnection.for('github').setting('excluded_logins', '')
                                                  .split(',').map { |login| login.strip.downcase }.compact_blank
  end

  def self.excluded?(login)
    login.blank? || login.end_with?('[bot]') || excluded_logins.include?(login.downcase)
  end
end
