# frozen_string_literal: true

# Be sure to restart your server when you modify this file.

# Define an application-wide content security policy.
# See the Securing Rails Applications Guide for more information:
# https://guides.rubyonrails.org/security.html#content-security-policy-header

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.font_src    :self, :data
    policy.img_src     :self, :data
    policy.object_src  :none
    policy.script_src  :self
    policy.style_src   :self, :unsafe_inline
    policy.base_uri    :self
    # Sign-in posts to /auth/github, which redirects to GitHub; browsers check that redirect against form-action.
    policy.form_action :self, 'https://github.com'
    policy.frame_ancestors :none
  end

  # Turbo copies the nonce from the first page into the scripts of pages it renders later,
  # so the nonce must stay the same for the whole session rather than change on every request.
  # It lives in the session because the session id is still blank on a visitor's first request.
  config.content_security_policy_nonce_generator = lambda { |request|
    request.session[:csp_nonce] ||= SecureRandom.base64(16)
  }
  config.content_security_policy_nonce_directives = %w[script-src]

  # Report violations in the browser console without enforcing the policy.
  config.content_security_policy_report_only = true
end
