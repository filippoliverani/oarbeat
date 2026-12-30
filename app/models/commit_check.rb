# frozen_string_literal: true

class CommitCheck < ApplicationRecord
  CI_STATES = %w[failing running passed].freeze
  FAILED_CONCLUSIONS = %w[failure timed_out action_required startup_failure].freeze
  FAILED_STATUSES = %w[failure error].freeze

  def self.state_for_check_run(run)
    return 'pending' unless run['status'] == 'completed'

    conclusion = run['conclusion']
    return 'failure' if FAILED_CONCLUSIONS.include?(conclusion)

    conclusion == 'success' ? 'success' : 'neutral'
  end

  def self.state_for_status(state)
    return 'failure' if FAILED_STATUSES.include?(state)

    state == 'success' ? 'success' : 'pending'
  end

  def self.record(rows)
    rows = rows.select { it[:sha].present? && it[:name].present? && it[:reported_at].present? }
    return if rows.empty?

    insert_all(rows, unique_by: %i[sha kind name]) # rubocop:disable Rails/SkipsModelValidations -- leaves stored results alone; only a newer one replaces them below
    rows.each { replace_older(it) }
    nil
  end

  def self.ci_states(shas)
    states_by_sha = where(sha: shas).distinct.pluck(:sha, :state)
                                    .group_by(&:first).transform_values { it.map(&:last) }
    states_by_sha.transform_values { ci_state(it) }.compact
  end

  def self.replace_older(row)
    older = where(row.slice(:sha, :kind, :name)).where(reported_at: ...row[:reported_at])
    older.update_all(**row.slice(:state, :external_id, :reported_at), updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations -- one guarded statement per result
  end
  private_class_method :replace_older

  def self.ci_state(states)
    return 'failing' if states.include?('failure')
    return 'running' if states.include?('pending')

    'passed' if states.include?('success')
  end
  private_class_method :ci_state
end
