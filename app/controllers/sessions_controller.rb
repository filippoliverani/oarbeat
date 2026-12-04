# frozen_string_literal: true

class SessionsController < ApplicationController
  allow_unauthenticated_access only: %i[new create failure]

  def new; end

  def create
    return redirect_to(new_session_path, alert: GithubMembership.denial_message) unless membership.allowed?

    start_new_session_for User.from_omniauth(auth)
    redirect_to after_authentication_url
  rescue GithubMembership::Unavailable => e
    Rails.logger.warn("GitHub membership check failed: #{e.message}")
    redirect_to new_session_path, alert: t('.unavailable')
  end

  def failure
    redirect_to new_session_path, alert: t('.alert')
  end

  def destroy
    terminate_session
    redirect_to new_session_path, status: :see_other
  end

  private

  def auth = request.env['omniauth.auth']

  def membership = GithubMembership.new(token: auth.credentials.token, login: auth.info.nickname)
end
