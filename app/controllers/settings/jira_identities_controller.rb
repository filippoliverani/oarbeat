# frozen_string_literal: true

module Settings
  class JiraIdentitiesController < ApplicationController
    before_action :require_contributor_metrics

    helper_method :logins

    def index
      @jira_identities = unmatched_first
    end

    def update
      @jira_identity = JiraIdentity.find(params.expect(:id))
      return reject_login unless known_login?(@jira_identity, github_login)

      @jira_identity.update!(github_login:)
      redirect_to settings_jira_identities_path, notice: t('.saved'), status: :see_other
    end

    private

    def github_login
      params.expect(jira_identity: [:github_login])[:github_login].to_s.strip
    end

    def known_login?(jira_identity, login)
      login.empty? || logins.include?(login) || login == jira_identity.github_login
    end

    def reject_login
      @jira_identity.errors.add(:github_login, t('.unknown_login'))
      @jira_identities = unmatched_first.map { it == @jira_identity ? @jira_identity : it }
      render :index, status: :unprocessable_content
    end

    def unmatched_first
      JiraIdentity.order(Arel.sql('github_login IS NOT NULL'), :display_name)
    end

    def logins
      @logins ||= PullRequest.where.not(author: nil).distinct.order(:author).pluck(:author)
                             .reject { Contributor.excluded?(it) }
    end
  end
end
