# frozen_string_literal: true

class Annotation < ApplicationRecord
  validates :occurred_on, presence: true
  validates :label, presence: true, length: { maximum: 40 }

  scope :in_range, ->(dates) { where(occurred_on: dates).order(:occurred_on, :id) }

  def bucket(granularity) = Metrics::Base.bucket(occurred_on, granularity)
end
