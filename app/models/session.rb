# frozen_string_literal: true

class Session < ApplicationRecord
  MAX_AGE = 2.weeks

  belongs_to :user

  scope :unexpired, -> { where(created_at: MAX_AGE.ago..) }
end
