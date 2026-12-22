# frozen_string_literal: true

class Session < ApplicationRecord
  MAX_AGE = 1.week

  belongs_to :user

  scope :expired, -> { where(created_at: ...MAX_AGE.ago) }
  scope :unexpired, -> { where(created_at: MAX_AGE.ago..) }
end
