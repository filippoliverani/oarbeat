# frozen_string_literal: true

module ProviderConnectionsHelper
  REQUIRED_SETTINGS = %w[repo app_name].freeze
  NUMERIC_SETTINGS = %w[pr_size_loc_threshold correlation_window_minutes stale_after_days].freeze

  def required_setting?(key) = REQUIRED_SETTINGS.include?(key)

  def numeric_setting?(key) = NUMERIC_SETTINGS.include?(key)
end
