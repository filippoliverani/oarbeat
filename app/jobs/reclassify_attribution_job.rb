# frozen_string_literal: true

class ReclassifyAttributionJob < ApplicationJob
  limits_concurrency to: 1, key: 'reclassify_attribution', duration: 30.minutes

  def perform
    classifier = AttributionClassifier.new
    PullRequest.includes(:commits).find_each { classifier.apply(it) }
  end
end
