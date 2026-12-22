# frozen_string_literal: true

class PullRequest < ApplicationRecord
  include Attributable
  include RepositoryScoped

  JIRA_ISSUE_KEY = /[A-Z][A-Z0-9]+-\d+/i

  SHIPPED_TO_PRODUCTION =
    "shipped.environment = '#{Deployment::PRODUCTION}' AND shipped.status = 'succeeded'".freeze

  DEPLOYED_COLUMNS = <<~SQL.squish
    pull_requests.*,
    shipped.deployed_at AS deployed_at,
    shipped.id AS shipped_deployment_id,
    (EXTRACT(EPOCH FROM shipped.deployed_at - COALESCE(pull_requests.first_commit_at, pull_requests.opened_at))
      / 3600.0)::float AS lead_time_hours
  SQL

  SHIPPED = <<~SQL.squish
    EXISTS (
      SELECT 1 FROM commits merge_commits
      INNER JOIN deployments shipped ON shipped.id = merge_commits.deployment_id
      WHERE merge_commits.sha = pull_requests.merge_commit_sha AND #{SHIPPED_TO_PRODUCTION}
    )
  SQL

  STAGE_JOINS = <<~SQL.squish
    LEFT JOIN issues ON issues.external_id = pull_requests.jira_issue_key
    LEFT JOIN commits merge_commits ON merge_commits.sha = pull_requests.merge_commit_sha
    LEFT JOIN deployments shipped ON shipped.id = merge_commits.deployment_id AND #{SHIPPED_TO_PRODUCTION}
  SQL

  CODING_SQL = ->(issue_started) { "pull_requests.opened_at - LEAST(#{issue_started}, pull_requests.first_commit_at)" }
  STAGE_HOURS_SQL = lambda { |interval|
    "CASE WHEN #{interval} IS NOT NULL THEN GREATEST(EXTRACT(EPOCH FROM #{interval}) / 3600.0, 0)::float END"
  }
  STAGE_SQL = {
    'coding' => CODING_SQL['issues.started_at'],
    'pickup' => 'pull_requests.first_reviewed_at - pull_requests.opened_at',
    'review' => 'pull_requests.merged_at - pull_requests.first_reviewed_at',
    'deploy' => 'shipped.deployed_at - pull_requests.merged_at'
  }.transform_values(&STAGE_HOURS_SQL).freeze
  STAGE_COLUMNS = STAGE_SQL.keys.index_with { "#{it}_hours" }.freeze

  belongs_to :issue, foreign_key: :jira_issue_key, primary_key: :external_id, optional: true, inverse_of: false
  has_many :commits, dependent: :nullify
  has_many :pr_reviews, dependent: :destroy
  has_many :pull_request_files, dependent: :delete_all

  scope :by_contributors, lambda {
    authored = where.not('pull_requests.author LIKE ?', '%[bot]')
    excluded_logins = Contributor.excluded_logins
    excluded_logins.empty? ? authored : authored.where.not('LOWER(pull_requests.author) IN (?)', excluded_logins)
  }
  scope :merged, -> { where.not(merged_at: nil) }
  scope :past_churn_window, -> { where(merged_at: ..Metrics::CodeChurn::WINDOW.ago) }
  scope :reviewed, -> { where.not(first_reviewed_at: nil) }
  scope :awaiting_review, -> { where(state: 'open', draft: false, first_reviewed_at: nil) }
  scope :deployed, lambda {
    joins('INNER JOIN commits merge_commits ON merge_commits.sha = pull_requests.merge_commit_sha')
      .joins('INNER JOIN deployments shipped ON shipped.id = merge_commits.deployment_id')
      .where(SHIPPED_TO_PRODUCTION)
      .select(DEPLOYED_COLUMNS)
  }
  scope :undeployed, -> { merged.where.not(SHIPPED) }
  scope :without_issue, -> { where(jira_issue_key: nil) }

  def self.extract_jira_issue_key(head_branch, title, project_key: nil)
    keys = [head_branch, title].flat_map { it.to_s.scan(JIRA_ISSUE_KEY) }.map(&:upcase)
    return keys.first if project_key.blank?

    keys.find { it.start_with?("#{project_key.upcase}-") }
  end

  def self.with_stages(for_author: nil)
    return with_own_stages.where(author: for_author) if for_author

    unscoped.from(merged.joins(STAGE_JOINS).select('pull_requests.*', *stage_columns(STAGE_SQL)), :pull_requests)
  end

  def self.with_own_stages
    unscoped.from(own_stages(merged.joins(STAGE_JOINS)), :pull_requests)
  end

  def self.own_stages(inner)
    own_issue_started = 'CASE WHEN jira_identities.github_login = pull_requests.author THEN issues.started_at END'
    own_coding = STAGE_HOURS_SQL[CODING_SQL[own_issue_started]]
    inner.joins('LEFT JOIN jira_identities ON jira_identities.account_id = issues.assignee_account_id')
         .select('pull_requests.*', *stage_columns(STAGE_SQL.merge('coding' => own_coding)))
  end
  private_class_method :own_stages

  def self.stage_columns(stage_sql)
    stage_sql.map { |stage, sql| "#{sql} AS #{stage}_hours" }
  end
  private_class_method :stage_columns

  def refresh_review_stats!
    counted = pr_reviews.given
    update_columns(first_reviewed_at: counted.minimum(:submitted_at), review_cycles: review_rounds(counted)) # rubocop:disable Rails/SkipsModelValidations -- must write nil, which upsert drops
  end

  def refresh_first_commit_at!
    update!(first_commit_at: commits.minimum(:authored_at))
  end

  def loc
    additions.to_i + deletions.to_i
  end

  private

  def review_rounds(counted)
    return 0 unless counted.exists?

    [counted.distinct.count(:commit_sha), 1].max
  end
end
