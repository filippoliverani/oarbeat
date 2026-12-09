# frozen_string_literal: true

class Deployment < ApplicationRecord
  has_many :commits, dependent: :nullify

  scope :production_succeeded, -> { where(environment: 'production', status: 'succeeded') }
end
