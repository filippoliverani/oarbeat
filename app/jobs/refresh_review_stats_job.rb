# frozen_string_literal: true

class RefreshReviewStatsJob < ApplicationJob
  def perform
    PullRequest.find_each(&:refresh_review_stats!)
  end
end
