# frozen_string_literal: true

module RepositoryScoped
  extend ActiveSupport::Concern

  included do
    scope :tracked, -> { where(repository: ProviderConnection.tracked_repository) }
  end
end
