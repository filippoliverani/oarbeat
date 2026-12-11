# frozen_string_literal: true

module EvidenceHelper
  def github_pull_request_url(pull_request)
    "https://github.com/#{github_repo}/pull/#{pull_request.number}"
  end

  def github_commit_url(sha)
    "https://github.com/#{github_repo}/commit/#{sha}"
  end

  def link_to_pull_request(pull_request)
    link_to "##{pull_request.number} #{pull_request.title}", github_pull_request_url(pull_request),
            class: 'text-accent underline underline-offset-2'
  end

  def awaiting_review_path(filters)
    pull_requests_path(filters.to_query.merge(awaiting_review: true, sort: 'opened_at', dir: 'asc'))
  end

  def reviewed_path(filters)
    pull_requests_path(filters.to_query.merge(reviewed: true, sort: 'first_review'))
  end

  def pull_requests_title(author:, path:, reviewer:, stage:)
    people = pull_requests_people_title(author:, reviewer:)
    return "#{t("stages.#{stage}")} time of #{people || 'merged PRs'}" if stage
    return "PRs that changed #{path}" if path

    people || 'Pull requests'
  end

  private

  def pull_requests_people_title(author:, reviewer:)
    return "PRs by #{author}, reviewed by #{reviewer}" if author && reviewer
    return "PRs by #{author}" if author

    "PRs reviewed by #{reviewer}" if reviewer
  end

  def github_repo
    @github_repo ||= ProviderConnection.for('github').setting('repo')
  end
end
