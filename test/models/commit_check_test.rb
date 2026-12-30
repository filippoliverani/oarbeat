# frozen_string_literal: true

require 'test_helper'

class CommitCheckTest < ActiveSupport::TestCase
  test 'a commit with one failed check is failing whatever the others say' do
    record('aaa', 'test', 'failure')
    record('aaa', 'lint', 'success')
    record('aaa', 'build', 'pending')

    assert_equal({ 'aaa' => 'failing' }, CommitCheck.ci_states(['aaa']))
  end

  test 'a commit with no failure and one check still running is running' do
    record('aaa', 'test', 'success')
    record('aaa', 'build', 'pending')

    assert_equal({ 'aaa' => 'running' }, CommitCheck.ci_states(['aaa']))
  end

  test 'a commit whose checks all succeeded or were skipped is passed, and one with only skipped checks has no state' do
    record('aaa', 'test', 'success')
    record('aaa', 'deploy preview', 'neutral')
    record('bbb', 'deploy preview', 'neutral')

    assert_equal({ 'aaa' => 'passed' }, CommitCheck.ci_states(%w[aaa bbb ccc]))
  end

  test 'an older result recorded after a newer one for the same check does not replace it' do
    record('aaa', 'test', 'success', reported_at: Time.utc(2026, 12, 5, 11))

    record('aaa', 'test', 'failure', reported_at: Time.utc(2026, 12, 5, 10))

    assert_equal({ 'aaa' => 'passed' }, CommitCheck.ci_states(['aaa']))
  end

  test 'a canceled check run does not make the commit failing' do
    record('aaa', 'test', 'success')
    record('aaa', 'lint', CommitCheck.state_for_check_run({ 'status' => 'completed', 'conclusion' => 'cancelled' }))

    assert_equal({ 'aaa' => 'passed' }, CommitCheck.ci_states(['aaa']))
  end

  private

  def record(sha, name, state, reported_at: Time.utc(2026, 12, 5, 10))
    CommitCheck.record([{ sha:, kind: 'check_run', name:, state:, external_id: name, reported_at: }])
  end
end
