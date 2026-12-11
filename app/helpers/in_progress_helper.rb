# frozen_string_literal: true

module InProgressHelper
  def in_progress_lead(work, stale_days:, jira_connected:)
    [(in_progress_issues_clause(work, stale_days) if jira_connected), pull_requests_clause(work)].compact.join(' ')
  end

  def in_progress_issues_clause(work, stale_days)
    stale_count = work.stale_count
    stale = ", #{stale_count} with no PR activity for #{pluralize(stale_days, 'day')} or more" if stale_count.positive?
    "#{pluralize(work.issues.size, 'issue')} in progress#{stale}."
  end

  def in_progress_empty_message(stale_days)
    return "No issue in progress has gone #{pluralize(stale_days, 'day')} without PR activity." if stale?
    return 'No issues in progress are assigned to you.' if assignee == Current.user&.github_login
    return "No issues in progress are assigned to #{assignee}." if assignee

    "No issues are in progress. Issues in #{Issue.in_progress_statuses.to_sentence} are listed here."
  end

  CI_GLYPHS = {
    'failing' => ['text-status-critical',
                  '<path d="M4 4l8 8M12 4l-8 8" fill="none" stroke="currentColor" stroke-width="2"/>'],
    'running' => ['text-ink-muted',
                  '<circle cx="8" cy="8" r="5" fill="none" stroke="currentColor" stroke-width="1.5" ' \
                  'stroke-dasharray="3 2"/>'],
    'passed' => ['text-status-good', '<path d="M3 8.5l3 3 7-7" fill="none" stroke="currentColor" stroke-width="2"/>']
  }.freeze

  # A status mark, icon and label, for a PR's CI state; failing needs someone, so it carries the attention weight.
  def ci_mark(state)
    color, shape = CI_GLYPHS.fetch(state)
    attention = state == 'failing'
    icon = tag.svg(shape.html_safe, class: "size-4 shrink-0 self-center #{color}", # rubocop:disable Rails/OutputSafety -- constant markup above
                                    viewBox: '0 0 16 16', 'aria-hidden': true)
    tag.span(class: ['inline-flex items-baseline gap-1 whitespace-nowrap',
                     attention ? 'font-medium text-ink' : 'text-ink-muted'],
             data: { attention: (true if attention) }) do
      safe_join([icon, t("ci_states.#{state}")])
    end
  end

  private

  def pull_requests_clause(work)
    waiting = work.waiting_for_review_count
    clauses = [waiting_clause(waiting), failing_clause(work.ci_failing_count, after_waiting: waiting.positive?)]
    "#{clauses.compact.join(' and ')}." if clauses.any?
  end

  def waiting_clause(count)
    "#{pluralize(count, 'PR')} #{agree(count, 'is', 'are')} waiting for a first review" if count.positive?
  end

  def failing_clause(count, after_waiting:)
    return unless count.positive?

    "#{after_waiting ? count : pluralize(count, 'PR')} #{agree(count, 'has', 'have')} CI failing"
  end

  def agree(count, one, many)
    count == 1 ? one : many
  end
end
