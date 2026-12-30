# frozen_string_literal: true

module EvidenceHelper
  def github_pull_request_url(pull_request)
    repository = pull_request.repository || ProviderConnection.tracked_repositories.first
    "https://github.com/#{repository}/pull/#{pull_request.number}"
  end

  def github_commit_url(sha, repository)
    "https://github.com/#{repository}/commit/#{sha}"
  end

  def github_blob_url(repository, sha, path, start_line:, end_line:)
    escaped = path.split('/').map { ERB::Util.url_encode(it) }.join('/')
    "https://github.com/#{repository}/blob/#{sha}/#{escaped}#L#{start_line}-L#{end_line}"
  end

  def smells_listed?(repository)
    (@smell_repositories ||= CodeSmell.repositories.to_set).include?(repository)
  end

  def link_to_pull_request(pull_request)
    link_to "#{short_repository_name(pull_request.repository)}##{pull_request.number} #{pull_request.title}",
            github_pull_request_url(pull_request), class: 'text-accent underline underline-offset-2'
  end

  def short_repository_name(repository)
    repository&.split('/')&.last if ProviderConnection.tracked_repositories.many?
  end

  def link_to_issue(issue)
    label = "#{issue.external_id} #{issue.title}"
    return label if jira_site_url.blank?

    link_to label, "#{jira_site_url}/browse/#{issue.external_id}", class: 'text-accent underline underline-offset-2'
  end

  def state_pill(state)
    attention = WorkInProgress::ATTENTION_STATES.include?(state)
    tag.span(t("pull_request_states.#{state}"),
             class: ['inline-block rounded-control border border-hairline px-1 text-center whitespace-nowrap',
                     attention ? 'font-medium text-ink' : 'text-ink-muted'],
             data: { attention: (true if attention) })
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

  def jira_site_url
    @jira_site_url ||= ProviderConnection.for('jira').setting('site_url')
  end
end
