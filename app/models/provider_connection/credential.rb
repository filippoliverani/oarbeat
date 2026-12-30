# frozen_string_literal: true

class ProviderConnection
  Credential = Data.define(:key, :value) do
    def ending
      value.last(4) if provider_issued? && long_enough_to_show_ending?
    end

    private

    def provider_issued? = %w[api_key api_token app_key].include?(key)

    def long_enough_to_show_ending? = value.length >= 12
  end
end
