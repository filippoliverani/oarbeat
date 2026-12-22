# frozen_string_literal: true

class ApplicationController < ActionController::Base
  include Authentication
  include Pagy::Method

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  helper_method :admin?, :contributor_metrics?, :sees_person?, :range_path

  private

  # The current page for another date range. A controller that renders inside another page's frame overrides it.
  def range_path(range) = url_for(Metrics::Filters.from_params(params).with(preset: range).to_query)

  def admin?
    Current.user&.admin? || false
  end

  def require_admin
    head :not_found unless admin?
  end

  def contributor_metrics?
    Current.user&.steward? || false
  end

  def sees_person?(login)
    contributor_metrics? || (login.present? && login == Current.user&.github_login)
  end

  def require_contributor_metrics
    head :not_found unless contributor_metrics?
  end

  def require_steward
    head :forbidden unless contributor_metrics?
  end
end
