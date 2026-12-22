# frozen_string_literal: true

module RepositoryScoped
  extend ActiveSupport::Concern

  included do
    scope :tracked, -> { where(repository: ProviderConnection.tracked_repositories) }
    scope :in_repository, ->(name) { name ? where(repository: name) : all }
  end
end
