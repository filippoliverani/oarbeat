# frozen_string_literal: true

class PrReview < ApplicationRecord
  belongs_to :pull_request

  scope :given, lambda {
    given = joins(:pull_request)
            .where('pr_reviews.reviewer <> pull_requests.author')
            .where.not('pr_reviews.reviewer LIKE ?', '%[bot]')
    excluded_logins = Contributor.excluded_logins
    excluded_logins.empty? ? given : given.where.not('LOWER(pr_reviews.reviewer) IN (?)', excluded_logins)
  }
end
