# frozen_string_literal: true

class SessionsController < ApplicationController
  allow_unauthenticated_access only: %i[new create failure]

  rescue_from GithubMembership::Unavailable, with: :membership_unavailable

  def new; end

  def create
    return redirect_to(new_session_path, alert: GithubMembership.denial_message) unless membership.allowed?

    start_new_session_for user
    redirect_to after_authentication_url
  end

  def failure
    redirect_to new_session_path, alert: t('.alert')
  end

  def destroy
    terminate_session
    redirect_to root_path, status: :see_other
  end

  private

  def auth = request.env['omniauth.auth']

  def user = User.from_omniauth(auth, first_admin_login: ENV.fetch('ADMIN_GITHUB_LOGIN', nil))

  def membership = GithubMembership.new(token: auth.credentials.token, login: auth.info.nickname)

  def membership_unavailable(error)
    Rails.logger.warn("GitHub membership check failed: #{error.message}")
    redirect_to new_session_path, alert: t('.unavailable')
  end
end
