# frozen_string_literal: true

module DeploymentsHelper
  # The marks the beat strip draws, so a deploy reads the same in the list as on the strip.
  DEPLOY_GLYPHS = {
    deploy: ['text-ink-muted', '<path d="M8 2v12" fill="none" stroke="currentColor" stroke-width="2"/>'],
    failed: ['text-status-critical',
             '<path d="M4 4l8 8M12 4l-8 8" fill="none" stroke="currentColor" stroke-width="2"/>'],
    rollback: ['text-ink', '<path d="M3 8h10M3 8l4-4M3 8l4 4" fill="none" stroke="currentColor" stroke-width="1.5"/>'],
    rework: ['text-ink-muted', '<rect x="1" y="6" width="14" height="4" rx="1" fill="currentColor"/>']
  }.freeze

  def deploy_glyph(kind, extra_class: nil)
    color, shape = DEPLOY_GLYPHS.fetch(kind)
    tag.svg(shape.html_safe, class: ['size-4 shrink-0', color, extra_class], # rubocop:disable Rails/OutputSafety -- constant markup above
                             viewBox: '0 0 16 16', 'aria-hidden': true)
  end

  # The flags of one deploy, most serious first: :failed, :rollback, :rework.
  def deploy_flags(deployment, failed_ids:, rework_ids:)
    [(:failed if failed_ids.include?(deployment.id)), (:rollback if deployment.is_rollback),
     (:rework if rework_ids.include?(deployment.id))].compact
  end

  def deploy_flags_label(flags)
    labels = { failed: 'failed', rollback: 'rollback', rework: 'during incident' }
    flags.map { labels.fetch(it) }.join(', ').upcase_first
  end

  def deploy_day_label(date)
    date.strftime(date.year == Time.zone.today.year ? '%A, %b %-d' : '%A, %b %-d, %Y')
  end
end
