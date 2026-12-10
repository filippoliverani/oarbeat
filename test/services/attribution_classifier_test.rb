# frozen_string_literal: true

require 'test_helper'

class AttributionClassifierTest < ActiveSupport::TestCase
  test 'with no rules a pull request stays unknown' do
    pull_request = pull_request_with_commit(message: "Fix totals\n\nCo-Authored-By: Claude <noreply@anthropic.com>")

    AttributionClassifier.new.apply(pull_request)

    assert_equal 'unknown', pull_request.reload.attribution
  end

  test 'a Co-Authored-By trailer rule marks the commit and its pull request' do
    rule(:commit_trailer, 'claude', :ai_assisted)
    pull_request = pull_request_with_commit(message: "Fix totals\n\nCo-Authored-By: Claude <noreply@anthropic.com>")

    AttributionClassifier.new.apply(pull_request)

    assert_equal %w[ai_assisted ai_assisted], [pull_request.reload.attribution, Commit.sole.attribution]
  end

  test 'a trailer written Co-authored-by in lower case matches the same rule' do
    rule(:commit_trailer, 'claude', :ai_assisted)
    pull_request = pull_request_with_commit(message: "Fix totals\n\nCo-authored-by: Claude <noreply@anthropic.com>")

    AttributionClassifier.new.apply(pull_request)

    assert_equal 'ai_assisted', pull_request.reload.attribution
  end

  test 'a label rule marks the pull request but not its commits' do
    rule(:pr_label, '\Aai-assisted\z', :ai_assisted)
    pull_request = pull_request_with_commit(message: 'Fix totals', labels: %w[enhancement ai-assisted])

    AttributionClassifier.new.apply(pull_request)

    assert_equal %w[ai_assisted unknown], [pull_request.reload.attribution, Commit.sole.attribution]
  end

  test 'a bot author rule marks the pull request as agent' do
    rule(:author_login, '\[bot\]\z', :agent)
    pull_request = pull_request_with_commit(message: 'Bump rack', author: 'dependabot[bot]')

    AttributionClassifier.new.apply(pull_request)

    assert_equal 'agent', pull_request.reload.attribution
  end

  test 'the first matching rule by position wins' do
    rule(:author_login, 'carol', :human, position: 2)
    rule(:commit_trailer, 'claude', :agent, position: 1)
    pull_request = pull_request_with_commit(message: "Fix\n\nCo-Authored-By: Claude <noreply@anthropic.com>")

    AttributionClassifier.new.apply(pull_request)

    assert_equal 'agent', pull_request.reload.attribution
  end

  test 'removing the rule and reclassifying returns the pull request to unknown' do
    trailer_rule = rule(:commit_trailer, 'claude', :ai_assisted)
    pull_request = pull_request_with_commit(message: "Fix\n\nCo-Authored-By: Claude <noreply@anthropic.com>")
    AttributionClassifier.new.apply(pull_request)

    trailer_rule.destroy!
    ReclassifyAttributionJob.perform_now

    assert_equal %w[unknown unknown], [pull_request.reload.attribution, Commit.sole.attribution]
  end

  private

  def rule(matcher, pattern, attribution, position: AttributionRule.next_position)
    AttributionRule.create!(matcher:, pattern:, attribution:, position:)
  end

  def pull_request_with_commit(message:, author: 'carol', labels: [])
    pull_request = PullRequest.create!(external_id: 'pr-1', number: 1, author:, labels:)
    pull_request.commits.create!(sha: 'abc123', message:, author:)
    pull_request
  end
end
