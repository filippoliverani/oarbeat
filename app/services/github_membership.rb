# frozen_string_literal: true

class GithubMembership
  API_URL = Providers::Github::Client::API_URL

  class Unavailable < StandardError
  end

  def self.gate_description
    return "Members of the #{allowed_team} GitHub team" if allowed_team.present?
    return "Members of the #{allowed_org} GitHub organisation" if allowed_org.present?

    'Sign-in is disabled: no organisation is configured.'
  end

  def self.denial_message
    gate = allowed_team.presence || allowed_org.presence
    return gate_description unless gate

    "Your GitHub account isn't in #{gate}."
  end

  def self.allowed_org = ENV.fetch('ALLOWED_GITHUB_ORG', nil)
  def self.allowed_team = ENV.fetch('ALLOWED_GITHUB_TEAM', nil)

  def initialize(token:, login:, http: Providers.http, org: self.class.allowed_org, team: self.class.allowed_team)
    @token = token
    @login = login
    @http = http
    @org = org
    @team = team
  end

  def allowed?
    return false unless membership_url

    response = http.get(membership_url, headers:)
    case response.status
    when 200 then response.json['state'] == 'active'
    when 404 then false
    else raise Unavailable, "GitHub answered #{response.status}"
    end
  rescue Providers::Http::Error => e
    raise Unavailable, e.message
  end

  private

  attr_reader :http, :login, :org, :team, :token

  def membership_url
    return team_membership_url if team.present?

    "#{API_URL}/user/memberships/orgs/#{org}" if org.present?
  end

  def team_membership_url
    team_org, slug = team.split('/', 2)
    "#{API_URL}/orgs/#{team_org}/teams/#{slug}/memberships/#{login}"
  end

  def headers
    { 'Accept' => 'application/vnd.github+json', 'Authorization' => "Bearer #{token}" }
  end
end
