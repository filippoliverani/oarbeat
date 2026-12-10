# frozen_string_literal: true

class AttributionClassifier
  TRAILER = /^co-authored-by:\s*(.+)$/i

  def initialize(rules: AttributionRule.ordered.to_a)
    @rules = rules
  end

  def classify_commit(commit)
    rules.find { commit_matches?(it, commit) }&.attribution&.to_sym || :unknown
  end

  def classify_pull_request(pull_request)
    rules.find { pull_request_matches?(it, pull_request) }&.attribution&.to_sym || :unknown
  end

  def apply(pull_request)
    record_attribution(pull_request, classify_pull_request(pull_request))
    pull_request.commits.each { record_attribution(it, classify_commit(it)) }
  end

  def match_count(rule, pull_requests)
    pull_requests.count { pull_request_matches?(rule, it) }
  end

  private

  attr_reader :rules

  def pull_request_matches?(rule, pull_request)
    case rule.matcher
    when 'pr_label' then pull_request.labels.any? { matches?(rule, it) }
    when 'author_login' then matches?(rule, pull_request.author)
    when 'commit_trailer' then pull_request.commits.any? { commit_matches?(rule, it) }
    else false
    end
  end

  def commit_matches?(rule, commit)
    case rule.matcher
    when 'commit_trailer' then trailers(commit).any? { matches?(rule, it) }
    when 'author_login' then matches?(rule, commit.author)
    else false
    end
  end

  def trailers(commit)
    commit.message.to_s.scan(TRAILER).flatten
  end

  def matches?(rule, value)
    value.present? && rule.regexp.match?(value)
  rescue Regexp::TimeoutError
    false
  end

  def record_attribution(record, attribution)
    record.update_columns(attribution:) unless record.attribution == attribution.to_s # rubocop:disable Rails/SkipsModelValidations -- a reclassification of every PR writes one column per changed row
  end
end
